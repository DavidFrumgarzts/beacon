import CoreGraphics
import Foundation

// Any city: where she is (Nominatim), the places to get help around her (Overpass), the areas to avoid at night
// (the researchAreas Cloud Function, every 14 days per city), red zones from police data (NYC, Chicago, San
// Francisco, Seattle, the UK), and her safe walk around all of them. Everything is saved on the phone with the same
// keys and shapes as the web app, so the map and routes still work with no signal.
// Pure rules are in Logic/City; the network calls are in CityFetch.swift.
@MainActor
final class CityService: ObservableObject {
    struct City: Codable, Equatable, Sendable {
        var name = ""
        var country = ""
        var countryCode = ""
        var at: [String: Double]?      // {lat, lng}, as the web app saves it
    }

    // A place she can walk to: her hotel, a saved place to get help, or a search result.
    struct Place: Codable, Equatable, Sendable, Identifiable {
        var name: String
        var lat: Double
        var lng: Double
        var detail: String = ""
        var id: String { "\(name)|\(lat)|\(lng)" }
        var point: GeoPoint { GeoPoint(lat: lat, lng: lng) }
    }

    // The walk on the map: the route around every area to avoid, its time, and what to know about it.
    struct Walk: Equatable, Sendable {
        var to: Place
        var path: [[Double]]
        var metres: Int
        var minutes: Int
        var zoneLine: String       // police data: "Goes around a red zone from police data."
        var quietNote: String      // amber: "Part of this route is unlit footpath, quiet after dark."
        var stepsText: String      // plain rules: "Rua do Lavradio 600 m, then Av. Mem de Sá 300 m."
        var avoidedAreas: Int      // areas to avoid (not police data) that the plain shortest way would cross
        var note: String           // the line to read: on-device AI, or the plain steps
        var ranOnDevice: Bool?     // nil = no AI wrote the note
        var way = ""               // a place she typed in Ask Beacon: "2.9 km · 36 min on busy, lit streets." ("" for other walks)
        var shortest: [[Double]] = []   // the shortest way, drawn as grey dashes; only when the walk above is longer than it
        var quick = false          // Apple's walking route, which touches no area to avoid: `way` says only that, and nothing about the streets
    }

    @Published private(set) var city: City
    @Published private(set) var places: [SafePlace] = []
    @Published private(set) var researched: [AvoidArea] = []
    @Published private(set) var researching = false
    @Published private(set) var policeSaved: [AvoidArea] = []    // every saved zone within 4 km of her and her walk
    @Published private(set) var walk: Walk?
    @Published private(set) var planning: String?               // "Finding the streets…" while a walk is worked out
    @Published var walkProblem: String?
    @Published var hotel: Place? { didSet { Self.write(hotel, Self.hotelKey) } }
    // A walk back to her hotel is the way back of a trip: FamilyAlerts may then tell her family when she stops
    // for 5+ minutes on the way (web: the saved trip). Ending the walk, or walking somewhere else, clears it, so
    // family never hears about a walk she ended. The other limits are FamilyAlertRules.shouldAlertStill's.
    private(set) var wayBack: FamilyAlertRules.WayBack?
    // Screen state shared by the map and its sheets: the area she tapped, and the "where to" picker.
    @Published var selected: AvoidArea?
    @Published var choosingWalk = false

    private var graph: WalkRouter.Graph?
    private var lastArrive: GeoPoint?
    private var busySquares = Set<String>()
    private var researchingCities = Set<String>()
    private let fetch = CityFetch()

    static let cityKey = "beacon.city", placesKey = "beacon.live.places", zonesKey = "beacon.redzones", hotelKey = "beacon.hotel"

    init() {
        city = Self.read(City.self, Self.cityKey) ?? City()
        hotel = Self.read(Place.self, Self.hotelKey)
        places = Self.read(SavedPlaces.self, Self.placesKey)?.places ?? []
        researched = city.name.isEmpty ? [] : (Self.read(AreaResearch.Saved.self, AreaResearch.key(city.name))?.areas ?? [])
    }

    // MARK: what the map shows

    // Researched areas that apply at this hour (the pack's own zones are drawn by HomeMap already).
    func researchedNow(hour: Int) -> [AvoidArea] { researched.filter { $0.activeAt(hour) } }

    // Police zones within a 30-minute walk of her, or on her walk.
    // Worked out again only when she has moved ~50 m or the zones or the walk changed (the map asks on every redraw).
    func policeShown(here: GeoPoint?) -> [AvoidArea] {
        let key = (here.map { Fixed.format("%.4f,%.4f", $0.lat, $0.lng) } ?? "-") + "|\(policeSaved.map(\.id))|\(walk?.metres ?? -1)|\(walk?.to.id ?? "")"
        if let shown = shownCache, shown.key == key { return shown.zones }
        let zones = Hotspots.zonesToShow(policeSaved, at: here.map { [$0.lat, $0.lng] }, graph: graph, lines: walk.map { [$0.path] } ?? [])
        shownCache = (key, zones)
        return zones
    }
    private var shownCache: (key: String, zones: [AvoidArea])?

    // Researched areas with an official source behind them may warn her like the pack's red zones. Police data never does.
    var warningZones: [SafetyZone] { AreaAlerts.warningZones(researched) }

    // The numbers, places and areas that are right for where she is (Logic/LocalHelp.swift).
    func help(_ pack: SafetyPack, at here: GeoPoint?) -> LocalHelp {
        let cityAt = city.at.flatMap { at in at["lat"].flatMap { lat in at["lng"].map { GeoPoint(lat: lat, lng: $0) } } }
        return LocalHelp.at(LocalHelp.Place(fix: here, city: city.name, country: city.country, countryCode: city.countryCode, cityAt: cityAt,
                                            bookingCountry: BookingStore.saved?.countryCode ?? "", found: places), pack: pack)
    }

    // MARK: arriving somewhere

    // Called with every GPS fix while Home is open. Does real work only after she has moved 300 m.
    func arrive(at here: GeoPoint, online: Bool) {
        if let last = lastArrive, last.meters(to: here) < 300 {
            // Same spot: only the areas to avoid are asked again, once their hour of waiting after a failed try is over.
            if online, !researching { Task { await research() } }
            return
        }
        refreshPoliceSaved(near: [here])
        guard online else { return } // tried again on the next fix once there is signal
        lastArrive = here
        Task {
            let haveCity = await updateCity(here)
            let havePlaces = await updatePlaces(here)
            await research()
            await loadZones(around: here)
            // The map servers were busy (the country decides which emergency numbers she sees): ask again at the next fix a minute from now, even if she hasn't moved.
            if !haveCity || !havePlaces { try? await Task.sleep(nanoseconds: 60_000_000_000); if lastArrive == here { lastArrive = nil } }
        }
    }

    // The address she saved in setup ("Where are you staying?" or a pasted booking): its city's areas to avoid
    // are asked for once and saved, so they are there when she arrives, signal or not. Where she is now (GPS)
    // stays in charge of the map, the places to get help and the police data (arrive(at:)).
    func scanStay(here: GeoPoint?, online: Bool) {
        guard online, let stay = BookingStore.saved, !stay.sample, stay.at.count == 2 else { return }
        let at = stay.hotelPoint
        if let done = stayScanned, done.meters(to: at) < 300 { return }
        stayScanned = at
        Task {
            var found = await fetch.reverse(at)
            if found?["country_code"] == nil { found = await fetch.reverseApple(at) }
            guard let address = found, let country = address["country"] else { stayScanned = nil; return }
            let name = CityPlaces.cityName(address: address, at: at)
            if !name.isEmpty { await research(name: name, country: country) }
        }
    }
    private var stayScanned: GeoPoint?

    private func updateCity(_ here: GeoPoint) async -> Bool {
        if !city.name.isEmpty, !city.countryCode.isEmpty, let at = city.at, let lat = at["lat"], let lng = at["lng"], GeoPoint(lat: lat, lng: lng).meters(to: here) < CityPlaces.sameCityMeters { return true }
        // OpenStreetMap first, then Apple's geocoder. Both failed (offline or busy): keep the last city.
        var found = await fetch.reverse(here)
        if found?["country_code"] == nil { found = await fetch.reverseApple(here) }
        guard let address = found else { return false }
        let name = CityPlaces.cityName(address: address, at: here)
        guard !name.isEmpty else { return false }
        city = City(name: name, country: address["country"] ?? "", countryCode: address["country_code"] ?? "", at: ["lat": here.lat, "lng": here.lng])
        Self.write(city, Self.cityKey)
        researched = Self.read(AreaResearch.Saved.self, AreaResearch.key(name))?.areas ?? []
        return true
    }

    private struct SavedPlaces: Codable { var center: [String: Double]; var savedAt: Double; var places: [SafePlace] }

    private func updatePlaces(_ here: GeoPoint) async -> Bool {
        if let saved = Self.read(SavedPlaces.self, Self.placesKey), let lat = saved.center["lat"], let lng = saved.center["lng"],
           GeoPoint(lat: lat, lng: lng).meters(to: here) < CityPlaces.placesCoverMeters { return true }
        guard let elements = await fetch.overpass(CityPlaces.placesQuery(here), timeout: 25) else { return false }
        let found = CityPlaces.oneEach(CityPlaces.places(from: elements))
        places = found
        Self.write(SavedPlaces(center: ["lat": here.lat, "lng": here.lng], savedAt: Date().timeIntervalSince1970 * 1000, places: found), Self.placesKey)
        return true
    }

    // Once per city every 14 days: the areas to avoid at night, from the researchAreas Cloud Function.
    func research() async { await research(name: city.name, country: city.country) }

    private func research(name: String, country: String) async {
        guard !name.isEmpty, !country.isEmpty, !researchingCities.contains(name) else { return }
        let key = AreaResearch.key(name), now = Date().timeIntervalSince1970 * 1000
        let was = Self.read(AreaResearch.Saved.self, key)
        let saved = was?.v == AreaResearch.version ? was : was.map { AreaResearch.Saved(v: AreaResearch.version, areas: $0.areas) }
        guard AreaResearch.needsResearch(saved, now: now, online: true) else { return }
        researchingCities.insert(name); researching = true
        defer { researchingCities.remove(name); researching = !researchingCities.isEmpty }
        var tried = saved ?? AreaResearch.Saved(); tried.triedAt = now
        Self.write(tried, key)
        guard let answer = await fetch.researchAreas(city: name, country: country) else { return } // tried again in an hour
        let next = AreaResearch.afterAnswer(saved, areas: answer.areas, partial: answer.partial, now: Date().timeIntervalSince1970 * 1000)
        Self.write(next, key)
        if city.name == name { researched = next.areas }
    }

    // MARK: red zones from police data

    private struct SavedSquare: Codable { var savedAt: Double; var src: String; var zones: [AvoidArea] }
    static let week: Double = 7 * 86_400_000, maxSquares = 20

    // Squares of 0.02° (about 2 km); the fetched box reaches 3.5 km around the square's middle, past a 30-minute walk.
    static func square(_ p: GeoPoint) -> [Double] { [(p.lat * 50).rounded() / 50, (p.lng * 50).rounded() / 50] }
    static func squareKey(_ sq: [Double]) -> String { sq.map { Fixed.format("%.2f", $0) }.joined(separator: ",") }

    private func loadZones(around here: GeoPoint) async {
        let at = [here.lat, here.lng]
        guard let src = CrimeData.sourceFor(at, countryCode: city.countryCode) else { return }
        let sq = Self.square(here), k = Self.squareKey(sq)
        var all = Self.read([String: SavedSquare].self, Self.zonesKey) ?? [:]
        if let have = all[k], Date().timeIntervalSince1970 * 1000 - have.savedAt < Self.week { return }
        guard !busySquares.contains(k) else { return }
        busySquares.insert(k); defer { busySquares.remove(k) }
        guard let zones = await fetch.policeZones(src: src, square: sq) else { return }
        all = Self.read([String: SavedSquare].self, Self.zonesKey) ?? [:]
        all[k] = SavedSquare(savedAt: Date().timeIntervalSince1970 * 1000, src: src, zones: zones)
        for old in all.keys.sorted(by: { all[$0]!.savedAt > all[$1]!.savedAt }).dropFirst(Self.maxSquares) { all[old] = nil }
        Self.write(all, Self.zonesKey)
        refreshPoliceSaved(near: [here] + (walk.map { [$0.to.point] } ?? []))
    }

    // The saved zones near these points (any age: with no signal old ones are better than none), within 4 km.
    // Where squares overlap, the busier of two overlapping zones is kept.
    static func zonesAround(_ points: [GeoPoint], radiusM: Double = 4000) -> [AvoidArea] {
        let all = read([String: SavedSquare].self, zonesKey) ?? [:]
        var out: [AvoidArea] = []
        for sq in all.values { for z in sq.zones where points.contains(where: { Hotspots.metresTo([$0.lat, $0.lng], z) <= radiusM }) { out.append(z) } }
        out.sort { $0.count > $1.count }
        var kept: [AvoidArea] = []
        for z in out where !kept.contains(where: { $0.id == z.id || Hotspots.metresTo(z.center, $0) == 0 }) { kept.append(z) }
        return kept
    }

    private func refreshPoliceSaved(near points: [GeoPoint]) { policeSaved = Self.zonesAround(points) }

    // MARK: the safe walk

    // Works out the walk from `from` to `place` around every area to avoid tonight (whatever their hours, since
    // walks happen later than they're planned): the pack's red zones, researched areas, and police data.
    func planWalk(from: GeoPoint, to place: Place, packZones: [SafetyZone], online: Bool) async {
        walkProblem = nil
        let straight = from.meters(to: place.point)
        if straight < 60 { walkProblem = "You're already there."; return }
        if straight > 6000 { walkProblem = "\(place.name) is \(NearbyFeed.distance(Int(straight))) away. That's too far to walk: take a taxi."; return }
        guard online else { walkProblem = "No signal: the streets for this walk aren't saved yet."; return }
        planning = "Finding the streets…"
        defer { planning = nil }
        guard let found = await routes(from: from, to: place, packZones: packZones, onStreets: { self.planning = "Walking around the areas to avoid…" }) else {
            walkProblem = "The map servers are busy. Try again in a minute."; return
        }
        if let quick = found.quick { show(quick, from: from, to: place, police: found.police); return }
        let (g, fastest, areas, police) = (found.graph, found.fastest, found.areas, found.police)
        let a = [from.lat, from.lng], b = [place.lat, place.lng]
        guard let safe = found.safe, safe.path.count > 1 else {
            let d = WalkRouter.directionTo(a, b)
            walkProblem = "No walking route found. \(place.name) is \(NearbyFeed.distance(d.metres)) \(d.compass)."
            return
        }
        graph = g
        let avoided = fastest.map { f in areas.filter { z in Hotspots.crosses(f.path, z) && !Hotspots.crosses(safe.path, z) }.count } ?? 0
        let steps = WalkRouter.stepsText(safe.steps)
        var w = Walk(to: place, path: [a] + safe.path + [b], metres: safe.metres, minutes: max(1, safe.minutes),
                     zoneLine: Hotspots.zoneLine(safe: safe, fastest: fastest, zones: police), quietNote: Hotspots.quietNote(safe),
                     stepsText: steps, avoidedAreas: avoided, note: steps, ranOnDevice: nil)
        walk = w
        policeSaved = police
        wayBack = Self.wayBack(from: from, to: place, hotel: hotel, now: Clock.nowMillis)
        // The note: Apple's on-device model writes it when it can (her route never leaves the phone); else the plain steps.
        if let answer = await WalkNote.write(w) {
            w.note = answer.text; w.ranOnDevice = answer.ranOnDevice
            if walk?.to == place { walk = w }
        }
    }

    private struct Routes: Sendable {
        var graph: WalkRouter.Graph
        var safe: WalkRouter.Route?
        var fastest: WalkRouter.Route?
        var areas: [AvoidArea]
        var police: [AvoidArea]
        var quick: Quick?          // set = Apple's route touches no area to avoid: show it; the graph is empty and unused
    }

    private struct Quick: Sendable { var path: [[Double]]; var metres: Int }

    // Apple's route as the walk on the map. Its card says the distance, the time and that no area to avoid is on
    // the way; nothing about lit streets, quiet paths or a shortest way, which only Beacon's own router knows.
    private func show(_ quick: Quick, from: GeoPoint, to place: Place, police: [AvoidArea]) {
        walkProblem = nil
        walk = Walk(to: place, path: quick.path, metres: quick.metres, minutes: QuickWalk.minutes(metres: quick.metres),
                    zoneLine: "", quietNote: "", stepsText: "", avoidedAreas: 0, note: "", ranOnDevice: nil,
                    way: Destination.quickWayText(metres: quick.metres), quick: true)
        policeSaved = police
        wayBack = Self.wayBack(from: from, to: place, hotel: hotel, now: Clock.nowMillis)
    }

    // The way between two points. Apple's walking route first (a second or two): when it touches no area to avoid
    // it is the answer (`quick`). Only when it touches one, or Apple has no route, the slow way: every street around
    // both ends from OpenStreetMap, and Beacon's own routes between them, around every area to avoid and the shortest.
    // Those start from the main street network (WalkRouter.onMainStreets). nil = the map servers didn't answer.
    private func routes(from: GeoPoint, to place: Place, packZones: [SafetyZone], onStreets: () -> Void = {}) async -> Routes? {
        let a = [from.lat, from.lng], b = [place.lat, place.lng]
        // Apple's route and the police data for both ends are asked for at the same time.
        async let apple = fetch.appleWalk(from: from, to: place.point)
        async let zonesHere: Void = loadZones(around: from)
        async let zonesThere: Void = loadZones(around: place.point)
        _ = await (zonesHere, zonesThere)
        let police = Self.zonesAround([from, place.point])
        let areas = packZones.filter { $0.level == .avoid }.map(AvoidArea.init(zone:)) + researched
        let rings = (areas + police).flatMap(\.rings)
        if let found = await apple {
            let path = [a] + found.path + [b]
            if !QuickWalk.touches(path, rings: rings) {
                return Routes(graph: WalkRouter.Graph(), areas: areas, police: police, quick: Quick(path: path, metres: found.metres))
            }
        }
        guard let ways = await fetch.overpass(WalkRouter.streetsQuery(box: WalkRouter.boxFor(a, b)), timeout: 30) else { return nil }
        onStreets()
        return await Task.detached {
            let g = WalkRouter.buildGraph(ways, avoid: rings)
            guard let ends = WalkRouter.onMainStreets(g, [a, b]) else { return Routes(graph: g, areas: areas, police: police) }
            return Routes(graph: g, safe: WalkRouter.route(g, from: ends[0], to: ends[1], mode: .safe),
                          fastest: WalkRouter.route(g, from: ends[0], to: ends[1], mode: .fastest), areas: areas, police: police)
        }.value
    }

    // MARK: a place typed into Ask Beacon

    enum Way: Sendable { case shown, busy, noRoute }

    // Nominatim: the place or address she typed, near her (nearOnly: only inside the box around her).
    func findPlace(_ name: String, near: GeoPoint, nearOnly: Bool) async -> Place? {
        await fetch.findPlace(name, near: near, city: city.name, nearOnly: nearOnly)
    }

    // The walk from `from` to a place she typed, around the areas to avoid, onto Home's map, with the shortest
    // way beside it when that is different. Ask Beacon says what went wrong, so no alert is raised here.
    func showWay(from: GeoPoint, to place: Place, packZones: [SafetyZone]) async -> Way {
        guard let found = await routes(from: from, to: place, packZones: packZones) else { return .busy }
        if let quick = found.quick { show(quick, from: from, to: place, police: found.police); return .shown }
        guard let safe = found.safe, safe.path.count > 1 else { return .noRoute }
        let a = [from.lat, from.lng], b = [place.lat, place.lng]
        let longer = found.fastest.map { safe.metres > $0.metres } ?? false
        graph = found.graph
        walkProblem = nil
        walk = Walk(to: place, path: [a] + safe.path + [b], metres: safe.metres, minutes: max(1, safe.minutes),
                    zoneLine: Hotspots.zoneLine(safe: safe, fastest: found.fastest, zones: found.police), quietNote: Hotspots.quietNote(safe),
                    stepsText: "", avoidedAreas: 0, note: "", ranOnDevice: nil,
                    way: Destination.wayText(safe, fastest: found.fastest), shortest: longer ? [a] + (found.fastest?.path ?? []) + [b] : [])
        policeSaved = found.police
        wayBack = Self.wayBack(from: from, to: place, hotel: hotel, now: Clock.nowMillis)
        return .shown
    }

    // A place she tapped on Home's map: the same walk as for a typed place, with no name lookup (the map already
    // knows where it is). Home shows `planning` while it runs; what went wrong is said in the "Safe walk" alert.
    func showWay(to name: String, at point: GeoPoint, from here: GeoPoint?, packZones: [SafetyZone], online: Bool) async {
        guard planning == nil else { return }   // one route at a time
        if let problem = Destination.tapProblem(name: name, from: here, to: point, online: online) { walkProblem = problem; return }
        guard let here else { return }
        planning = Destination.working(name)
        defer { planning = nil }
        switch await showWay(from: here, to: Place(name: name, lat: point.lat, lng: point.lng), packZones: packZones) {
        case .busy: walkProblem = Destination.busy
        case .noRoute: walkProblem = Destination.noRoute(name)
        case .shown: break
        }
    }

    // Only a walk to her saved hotel is a way back.
    nonisolated static func wayBack(from: GeoPoint, to place: Place, hotel: Place?, now: Millis) -> FamilyAlertRules.WayBack? {
        guard let hotel, hotel.point.meters(to: place.point) < 50 else { return nil }
        return FamilyAlertRules.WayBack(place: from, home: hotel.point, savedAt: now)
    }

    // She picked her hotel on the map (the Safe walk picker).
    func pickHotel(_ place: Place) {
        hotel = place
        BookingStore.hotelPicked(place)
    }

    func endWalk() { walk = nil; walkProblem = nil; wayBack = nil }

    // MARK: storage (UserDefaults, JSON, like the web app's localStorage)

    static func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    static func write<T: Encodable>(_ value: T?, _ key: String) {
        guard let value else { UserDefaults.standard.removeObject(forKey: key); return }
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }
}

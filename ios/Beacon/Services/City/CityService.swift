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
        var risks: WalkRisks       // what it can't get around; no default, so every way of making a walk must say
        var quietNote: String      // "Part of this route is unlit footpath, quiet after dark."
        var stepsText: String      // plain rules: "Rua do Lavradio 600 m, then Av. Mem de Sá 300 m."
        var avoidedAreas: Int      // areas to avoid (not police data) that the plain shortest way would cross
        var note: String           // the line to read: on-device AI, or the plain steps
        var ranOnDevice: Bool?     // nil = no AI wrote the note
        var way: [String] = []     // facts about the way for the card's description: "On busy, lit streets." (never a warning: see risks)
        var shortest: [[Double]] = []   // the shortest way, drawn as grey dashes; only when the walk above is longer than it
        var quick = false          // Apple's walking route, which touches no area to avoid: `way` says only that, and nothing about the streets

        // Which walk this is: the same one when only its note changes. Her late alert (FamilyServices), the Lock
        // Screen and the walking map all go by it, so a new key is a new walk with a new clock.
        var key: String { "\(to.id)|\(metres)" }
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
    // Screen state shared by the map and its sheets: the area she tapped, and the "where to" picker.
    @Published var selected: AvoidArea?
    @Published var choosingWalk = false

    private var graph: WalkRouter.Graph?
    private var lastArrive: GeoPoint?
    private var busySquares = Set<String>()
    private var researchingCities = Set<String>()
    private let fetch = CityFetch()
    private let streets = StreetStore()
    private var savingStreets = false, streetsFailedAt: Double = 0

    static let cityKey = "beacon.city", placesKey = "beacon.live.places", zonesKey = "beacon.redzones", hotelKey = "beacon.hotel"

    init() {
        city = Self.read(City.self, Self.cityKey) ?? City()
        hotel = Self.read(Place.self, Self.hotelKey)
        places = Self.read(SavedPlaces.self, Self.placesKey)?.places ?? []
        researched = DebugRedArea.added(to: city.name.isEmpty ? [] : (Self.read(AreaResearch.Saved.self, AreaResearch.key(city.name))?.areas ?? []))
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

    // Every researched or marked red area warns her, at its own hours, like the pack's red zones.
    var warningZones: [SafetyZone] { AreaAlerts.warningZones(researched) }

    // Every red area on the map may alert her people, at any hour, police data too (as one area, however many overlap).
    func alertZones(here: GeoPoint) -> [SafetyZone] { AreaAlerts.alertZones(researched + policeShown(here: here)) }

    // The numbers, places and areas that are right for where she is (Logic/LocalHelp.swift).
    func help(_ pack: SafetyPack, at here: GeoPoint?) -> LocalHelp {
        let cityAt = city.at.flatMap { at in at["lat"].flatMap { lat in at["lng"].map { GeoPoint(lat: lat, lng: $0) } } }
        return LocalHelp.at(LocalHelp.Place(fix: here, city: city.name, country: city.country, countryCode: city.countryCode, cityAt: cityAt,
                                            bookingCountry: BookingStore.saved?.countryCode ?? "", found: places), pack: pack)
    }

    // MARK: arriving somewhere

    // Called with every GPS fix while Home is open. Does real work only after she has moved 300 m.
    func arrive(at here: GeoPoint, online: Bool) {
        if online { saveStreets(near: here) }
        if let last = lastArrive, last.meters(to: here) < 300 {
            // Same spot: only the areas to avoid are asked again, once their hour of waiting after a failed try is over.
            if online, !researching { Task { await research() } }
            return
        }
        refreshPoliceSaved(near: [here] + (walk.map { [$0.to.point] } ?? []))   // so a warning about the far end stays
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

    // Saves the streets around her and around where she's staying, so routes work with no connection. One download
    // at a time; after a failed one it waits 3 minutes (the map servers are free and often busy).
    private func saveStreets(near here: GeoPoint) {
        let now = Date().timeIntervalSince1970 * 1000
        guard !savingStreets, now - streetsFailedAt > 180_000 else { return }
        let home = (hotel ?? BookingStore.saved.flatMap { BookingStore.hotel(for: $0) })?.point
        let places = [here] + (home.map { [$0] } ?? [])
        savingStreets = true
        Task {
            defer { savingStreets = false }
            guard let place = SavedStreets.needed(places, areas: await streets.areas(), now: now) else { return }
            for radius in SavedStreets.radii {
                let box = SavedStreets.box(around: place, radius: radius)
                guard let ways = await fetch.overpass(WalkRouter.streetsQuery(box: box), timeout: 60), !ways.isEmpty else { continue }
                if await streets.save(ways, box: box, now: Date().timeIntervalSince1970 * 1000, keep: places) { return }
            }
            streetsFailedAt = Date().timeIntervalSince1970 * 1000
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
        researched = DebugRedArea.added(to: Self.read(AreaResearch.Saved.self, AreaResearch.key(name))?.areas ?? [])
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
        if city.name == name { researched = DebugRedArea.added(to: next.areas) }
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
        planning = "Finding the streets…"
        defer { planning = nil }
        guard let found = await routes(from: from, to: place, packZones: packZones, onStreets: { self.planning = "Walking around the areas to avoid…" }) else {
            walkProblem = Destination.noStreets(online: online); return
        }
        if let quick = found.quick { show(quick, from: from, to: place, areas: found.areas + found.police); return }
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
        let line = [a] + safe.path + [b]
        var w = Walk(to: place, path: line, metres: safe.metres, minutes: max(1, safe.minutes),
                     zoneLine: Hotspots.zoneLine(safe: safe, fastest: fastest, zones: police),
                     risks: WalkRisks(dangerMetres: safe.dangerMetres, placeInside: false, policeZone: nil).adding(line: line, to: place.point, areas: areas + police), quietNote: Hotspots.quietNote(safe),
                     stepsText: steps, avoidedAreas: avoided, note: steps, ranOnDevice: nil)
        walk = w
        refreshPoliceSaved(near: [from, place.point])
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
        var saved = false          // made from saved streets, because nothing came from the network
        var quick: Quick?          // set = Apple's route touches no area to avoid: show it; the graph is empty and unused
    }

    private struct Quick: Sendable { var path: [[Double]]; var metres: Int }

    // Apple's route as the walk on the map. Its words say the distance, the time and that no area to avoid is on
    // the way; nothing about lit streets, quiet paths or a shortest way, which only Beacon's own router knows.
    private func show(_ quick: Quick, from: GeoPoint, to place: Place, areas: [AvoidArea]) {
        walkProblem = nil
        let risks = WalkRisks.none.adding(line: quick.path, to: place.point, areas: areas)   // also a corner between touches' 15 m points
        walk = Walk(to: place, path: quick.path, metres: quick.metres, minutes: QuickWalk.minutes(metres: quick.metres),
                    zoneLine: "", risks: risks, quietNote: "", stepsText: "", avoidedAreas: 0, note: "", ranOnDevice: nil,
                    way: RouteDetails.claims([Destination.quickWayDetails], allowed: risks == .none && areasLoaded([from, place.point])), quick: true)
        refreshPoliceSaved(near: [from, place.point])
    }

    // Is it known which areas to avoid are near these points? Only then may a route say it has none on the way: this
    // city's areas were fully looked up, and the police data is saved wherever there is any.
    private func areasLoaded(_ points: [GeoPoint]) -> Bool {
        guard !city.name.isEmpty, !city.countryCode.isEmpty, let lat = city.at?["lat"], let lng = city.at?["lng"],
              let saved = Self.read(AreaResearch.Saved.self, AreaResearch.key(city.name)), saved.v == AreaResearch.version, saved.savedAt > 0
        else { return false }
        let squares = Self.read([String: SavedSquare].self, Self.zonesKey) ?? [:]
        return points.allSatisfy { p in
            GeoPoint(lat: lat, lng: lng).meters(to: p) < CityPlaces.sameCityMeters
                && (CrimeData.sourceFor([p.lat, p.lng], countryCode: city.countryCode) == nil || squares[Self.squareKey(Self.square(p))] != nil)
        }
    }

    // What to warn about on this walk now: what was known when it was made, and any area on the map since then. Only
    // for showing: the walk itself never changes, so its late clock doesn't restart. Worked out again only when the
    // walk or the areas changed (Home asks on every redraw).
    func risks(of walk: Walk, packZones: [SafetyZone]) -> WalkRisks {
        if let c = risksCache, c.walk == walk, c.pack == packZones, c.researched == researched, c.police == policeSaved { return c.risks }
        let areas = packZones.filter { $0.level == .avoid }.map(AvoidArea.init(zone:)) + researched + policeSaved
        let risks = walk.risks.adding(line: walk.path, to: walk.to.point, areas: areas)
        risksCache = (walk, packZones, researched, policeSaved, risks)
        return risks
    }
    private var risksCache: (walk: Walk, pack: [SafetyZone], researched: [AvoidArea], police: [AvoidArea], risks: WalkRisks)?

    // The way between two points. Apple's walking route first (a second or two): when it touches no area to avoid
    // it is the answer (`quick`). Only when it touches one, or Apple has no route, the slow way: every street around
    // both ends, and Beacon's own routes between them, around every area to avoid and the shortest. The streets saved on
    // the phone are used first (no connection needed, and faster), then OpenStreetMap's servers. Those routes start from
    // the main street network (WalkRouter.onMainStreets). "Offline" is only a hint: with no saved streets the network
    // is tried anyway. nil = no saved streets there, and nothing from the network.
    private func routes(from: GeoPoint, to place: Place, packZones: [SafetyZone], onStreets: () -> Void = {}) async -> Routes? {
        let a = [from.lat, from.lng], b = [place.lat, place.lng]
        let online = AppServices.shared.network.isOnline
        // Apple's route and the police data for both ends are asked for at the same time. On a weak signal the police
        // data gets 4 seconds; what is saved is used meanwhile, and the new data is saved when it comes.
        async let first = online ? fetch.appleWalk(from: from, to: place.point) : nil
        if online {
            let zones = Task { await self.loadZones(around: from); await self.loadZones(around: place.point) }
            await Self.wait(for: zones, atMost: 4)
        }
        let police = Self.zonesAround([from, place.point])
        let areas = packZones.filter { $0.level == .avoid }.map(AvoidArea.init(zone:)) + researched
        let rings = (areas + police).flatMap(\.rings)
        func clean(_ found: (path: [[Double]], metres: Int)?) -> Routes? {
            guard let found else { return nil }
            let path = [a] + found.path + [b]
            guard !QuickWalk.touches(path, rings: rings) else { return nil }
            return Routes(graph: WalkRouter.Graph(), areas: areas, police: police, quick: Quick(path: path, metres: found.metres))
        }
        let apple = await first
        if let quick = clean(apple) { return quick }
        if let found = await streets.walk(from: from, to: place.point, avoid: rings) {
            return Routes(graph: found.graph, safe: found.safe, fastest: found.fastest, areas: areas, police: police, saved: apple == nil)
        }
        if !online, let quick = clean(await fetch.appleWalk(from: from, to: place.point)) { return quick }
        guard let ways = await fetch.overpass(WalkRouter.streetsQuery(box: WalkRouter.boxFor(a, b)), timeout: 30) else { return nil }
        onStreets()
        return await Task.detached {
            let g = WalkRouter.buildGraph(ways, avoid: rings)
            guard let ends = WalkRouter.onMainStreets(g, [a, b]) else { return Routes(graph: g, areas: areas, police: police) }
            return Routes(graph: g, safe: WalkRouter.route(g, from: ends[0], to: ends[1], mode: .safe),
                          fastest: WalkRouter.route(g, from: ends[0], to: ends[1], mode: .fastest), areas: areas, police: police)
        }.value
    }

    // Waits for `work`, but not longer than this; the work itself goes on.
    private static func wait(for work: Task<Void, Never>, atMost seconds: Double) async {
        let gate = Gate()
        await withCheckedContinuation { (next: CheckedContinuation<Void, Never>) in
            gate.next = next
            Task { @MainActor in await work.value; gate.open() }
            Task { @MainActor in try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); gate.open() }
        }
    }
    @MainActor private final class Gate {
        var next: CheckedContinuation<Void, Never>?
        func open() { next?.resume(); next = nil }
    }

    // A saved place with this name (the places to get help, or where she's staying), for when names can't be looked up.
    func savedPlace(named typed: String, also places: [SafePlace]) -> Place? {
        let all = (hotel.map { [$0] } ?? []) + places.map { Place(name: $0.name, lat: $0.lat, lng: $0.lng) }
        return Destination.savedMatch(typed, in: all.map(\.name)).map { all[$0] }
    }

    // MARK: a place typed into Ask Beacon

    enum Way: Sendable { case shown, busy, noRoute, dropped }

    // A route Ask Beacon is still finding belongs to the number from when she asked. Leaving Ask Beacon or pressing
    // Navigate changes it, so that route can't take the place of her walk later and restart its late clock.
    private(set) var askRoutes = 0
    func dropAskRoutes() { askRoutes += 1 }

    // Nominatim: the place or address she typed, near her (nearOnly: only inside the box around her).
    func findPlace(_ name: String, near: GeoPoint, nearOnly: Bool) async -> Place? {
        await fetch.findPlace(name, near: near, city: city.name, nearOnly: nearOnly)
    }

    // The walk from `from` to a place she typed, around the areas to avoid, onto Home's map, with the shortest
    // way beside it when that is different. Ask Beacon says what went wrong, so no alert is raised here.
    // asked: `askRoutes` when she asked in Ask Beacon; nil = she asked on Home or the SOS screen.
    func showWay(from: GeoPoint, to place: Place, packZones: [SafetyZone], asked: Int? = nil) async -> Way {
        let result = await routes(from: from, to: place, packZones: packZones)
        if let asked, asked != askRoutes { return .dropped }   // no await from here to `walk =`
        guard let found = result else { return .busy }
        if let quick = found.quick { show(quick, from: from, to: place, areas: found.areas + found.police); return .shown }
        guard let safe = found.safe, safe.path.count > 1 else { return .noRoute }
        let a = [from.lat, from.lng], b = [place.lat, place.lng]
        let longer = found.fastest.map { safe.metres > $0.metres } ?? false
        let line = [a] + safe.path + [b]
        let risks = WalkRisks(dangerMetres: safe.dangerMetres, placeInside: false, policeZone: nil)
            .adding(line: line, to: place.point, areas: found.areas + found.police)
        let quietNote = Hotspots.quietNote(safe)
        graph = found.graph
        walkProblem = nil
        let way = RouteDetails.claims(Destination.wayDetails(safe, fastest: found.fastest, risks: risks, quietNote: quietNote),
                                      allowed: areasLoaded([from, place.point]))
        walk = Walk(to: place, path: line, metres: safe.metres, minutes: max(1, safe.minutes),
                    zoneLine: Hotspots.zoneLine(safe: safe, fastest: found.fastest, zones: found.police),
                    risks: risks, quietNote: quietNote, stepsText: "", avoidedAreas: 0, note: "", ranOnDevice: nil,
                    way: way + (found.saved ? [Destination.savedWayText(safe.steps)] : []), shortest: longer ? [a] + (found.fastest?.path ?? []) + [b] : [])
        refreshPoliceSaved(near: [from, place.point])   // not found.police: newer data may have come since
        return .shown
    }

    // A place she tapped on Home's map: the same walk as for a typed place, with no name lookup (the map already
    // knows where it is). Home shows `planning` while it runs; what went wrong is said in the "Safe walk" alert.
    func showWay(to name: String, at point: GeoPoint, from here: GeoPoint?, packZones: [SafetyZone], online: Bool) async {
        guard planning == nil else { return }   // one route at a time
        if let problem = Destination.tapProblem(name: name, from: here, to: point) { walkProblem = problem; return }
        guard let here else { return }
        planning = Destination.working(name)
        defer { planning = nil }
        switch await showWay(from: here, to: Place(name: name, lat: point.lat, lng: point.lng), packZones: packZones) {
        case .busy: walkProblem = Destination.noStreets(online: online)
        case .noRoute: walkProblem = Destination.noRoute(name)
        case .shown, .dropped: break
        }
    }

    // She picked her hotel on the map (the Safe walk picker).
    func pickHotel(_ place: Place) {
        hotel = place
        BookingStore.hotelPicked(place)
    }

    func endWalk() { walk = nil; walkProblem = nil }

    // MARK: storage (UserDefaults, JSON, like the web app's localStorage)

    static func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    static func write<T: Encodable>(_ value: T?, _ key: String) {
        guard let value else { UserDefaults.standard.removeObject(forKey: key); return }
        if let data = try? JSONEncoder().encode(value) { UserDefaults.standard.set(data, forKey: key) }
    }
}

import CoreLocation
import FirebaseFunctions
import Foundation
import MapKit

// The network side of Any city: OpenStreetMap (Nominatim, Overpass), the police data feeds, and the researchAreas
// Cloud Function. Every call returns nil when offline or busy; CityService then keeps what it saved.
// All of these are free and keyless (OpenStreetMap data © OpenStreetMap contributors, ODbL).
struct CityFetch: Sendable {
    private static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.httpAdditionalHeaders = ["User-Agent": "Beacon-iOS (safety app)"]
        return URLSession(configuration: c)
    }()

    func json(_ url: URL, timeout: Double = 45) async -> Any? {
        var req = URLRequest(url: url); req.timeoutInterval = timeout
        guard let (data, res) = try? await Self.session.data(for: req), (res as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONSerialization.jsonObject(with: data)
    }

    // Nominatim reverse geocode -> its "address" (city, town, country, country_code…).
    func reverse(_ at: GeoPoint) async -> [String: String]? {
        guard let obj = await json(CityPlaces.reverseURL(at), timeout: 10) as? [String: Any], let address = obj["address"] as? [String: Any] else { return nil }
        return address.compactMapValues { $0 as? String }
    }

    // A named place or an address near her, from Nominatim (web/live/js/trips.js findPlace). nil when nothing is found.
    func findPlace(_ name: String, near: GeoPoint, city: String, nearOnly: Bool) async -> CityService.Place? {
        guard let url = Destination.searchURL(name, near: near, city: city, nearOnly: nearOnly),
              let hit = (await json(url, timeout: 10) as? [[String: Any]])?.first,
              let lat = (hit["lat"] as? String).flatMap(Double.init), let lng = (hit["lon"] as? String).flatMap(Double.init) else { return nil }
        let found = hit["name"] as? String ?? ""
        return CityService.Place(name: found.isEmpty ? name : found, lat: lat, lng: lng)
    }

    // The same answer from Apple's free geocoder, for when Nominatim is busy.
    func reverseApple(_ at: GeoPoint) async -> [String: String]? {
        guard let mark = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: at.lat, longitude: at.lng), preferredLocale: Locale(identifier: "en_US")).first,
              let code = mark.isoCountryCode else { return nil }
        return ["city": mark.locality ?? "", "county": mark.subAdministrativeArea ?? "", "state": mark.administrativeArea ?? "",
                "country": mark.country ?? "", "country_code": code.lowercased()]
    }

    // Apple's walking route between two points (MapKit: free, no key): its line and its length in metres.
    // nil when offline, when Apple has no walking route, or after 6 seconds; Beacon's own router is used then.
    @MainActor
    func appleWalk(from: GeoPoint, to: GeoPoint) async -> (path: [[Double]], metres: Int)? {
        func item(_ p: GeoPoint) -> MKMapItem {
            if #available(iOS 26.0, *) { return MKMapItem(location: CLLocation(latitude: p.lat, longitude: p.lng), address: nil) }
            return MKMapItem(placemark: MKPlacemark(coordinate: p.coordinate))
        }
        let request = MKDirections.Request()
        request.source = item(from); request.destination = item(to)
        request.transportType = .walking
        let directions = MKDirections(request: request)
        let giveUp = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 6_000_000_000)
            if !Task.isCancelled { directions.cancel() }
        }
        defer { giveUp.cancel() }
        guard let route = try? await directions.calculate().routes.first, route.polyline.pointCount > 1 else { return nil }
        var coords = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: route.polyline.pointCount)
        route.polyline.getCoordinates(&coords, range: NSRange(location: 0, length: coords.count))
        return (coords.map { [$0.latitude, $0.longitude] }, Int(route.distance.rounded()))
    }

    // One Overpass query, to every public server at once: the first good answer wins and the rest are cancelled,
    // so a hanging server can't hide police and hospitals (web/live/js/places.js overpass).
    func overpass(_ query: String, timeout: Double) async -> [OsmElement]? {
        let allowed = CharacterSet.alphanumerics.union(.init(charactersIn: "-._~"))
        let body = Data(("data=" + (query.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")).utf8)
        return await Overpass.firstAnswer { server in
            var req = URLRequest(url: URL(string: server)!)
            req.httpMethod = "POST"; req.timeoutInterval = timeout
            req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            req.httpBody = body
            guard let (data, res) = try? await Self.session.data(for: req), (res as? HTTPURLResponse)?.statusCode == 200 else { return nil }
            return try? JSONDecoder().decode(OverpassReply.self, from: data)
        }
    }

    // The red zones for one ~2 km square, from the source that covers it. Only the zones are kept, never the reports.
    func policeZones(src: String, square sq: [Double]) async -> [AvoidArea]? {
        let box = CrimeData.boxAround(sq, km: 3.5)
        if src == "nyc" {
            let latest = ((await json(CrimeData.nycLatestURL)) as? [[String: Any]])?.first?["d"] as? String
            let since = oneYearBefore(latest)
            var rows: [[String: Any]] = []
            for url in CrimeData.nycURLs(box: box, since: since) {
                guard let part = await json(url) as? [[String: Any]] else { return nil }
                rows += part
            }
            return Hotspots.hotspots(CrimeData.parseNyc(rows), meta: CrimeData.describe("nyc"))
        }
        if CrimeData.usCities[src] != nil {
            let latest = ((await json(CrimeData.cityLatestURL(src))) as? [[String: Any]])?.first?["d"] as? String
            guard let rows = await json(CrimeData.cityURL(src, box: box, since: oneYearBefore(latest))) as? [[String: Any]] else { return nil }
            return Hotspots.hotspots(CrimeData.parseCity(rows), meta: CrimeData.describe(src))
        }
        guard let dates = await json(CrimeData.ukLatestURL) as? [[String: Any]], let latest = dates.first?["date"] as? String else { return nil }
        // One request at a time: the API answers 429 to bursts. A failed request is tried once more after a pause.
        var rows: [[String: Any]] = []
        for url in CrimeData.ukURLs(sq, months: CrimeData.lastMonths(latest)) {
            if let part = await json(url) as? [[String: Any]] { rows += part; continue }
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard let again = await json(url) as? [[String: Any]] else { return nil }
            rows += again
        }
        return Hotspots.hotspots(CrimeData.parseUk(rows), meta: CrimeData.describe("uk"))
    }

    // The 12 months up to the newest report published (the feeds publish with a lag).
    private func oneYearBefore(_ latest: String?) -> Date {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withFullDate]
        let d = latest.flatMap { f.date(from: String($0.prefix(10))) } ?? Date()
        return Calendar(identifier: .gregorian).date(byAdding: .year, value: -1, to: d) ?? d
    }

    struct Researched: Sendable { var areas: [AvoidArea]; var partial: Bool }

    // The researchAreas Cloud Function (us-central1, App Check enforced). Needs Firebase and the anonymous sign-in;
    // without GoogleService-Info.plist it returns nil and Beacon uses what it saved (or nothing).
    @MainActor
    func researchAreas(city: String, country: String) async -> Researched? {
        guard FirebaseSetup.started else { SyncLog.note("researchAreas: Firebase is off"); return nil }
        if FirebaseSetup.uid == nil { await FirebaseSetup.waitForSignIn() }
        guard FirebaseSetup.uid != nil else { SyncLog.note("researchAreas: not signed in"); return nil }
        let callable = Functions.functions(region: "us-central1").httpsCallable("researchAreas")
        callable.timeoutInterval = 200
        SyncLog.note("researchAreas: asking for \(city), \(country)")
        do {
            let result = try await callable.call(["city": city, "country": country])
            guard let data = result.data as? [String: Any], let raw = data["areas"] as? [[String: Any]] else { SyncLog.note("researchAreas: odd answer"); return nil }
            SyncLog.note("researchAreas: \(raw.count) areas for \(city)")
            return Researched(areas: AvoidArea.researched(raw), partial: data["partial"] as? Bool ?? false)
        } catch {
            SyncLog.note("researchAreas failed: \(error.localizedDescription)")
            return nil
        }
    }
}

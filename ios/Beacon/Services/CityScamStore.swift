import CoreLocation
import Foundation

// Which city you're in, and the scams saved for it (the iOS twin of the city part of web/live/js/city.js).
// The city comes from the phone's position (Apple's geocoder names it, only when you've moved more than
// 20 km; the last one is saved, so it still shows with no signal). Before the phone knows where you are,
// the saved pack's city is used. While online, the cloud model is asked once a day for scams travelers
// report there (AiFeatures.cityScams, cloud only), and the list is saved on the phone for offline use.
@MainActor
final class CityScamStore: ObservableObject {
    static let shared = CityScamStore()

    @Published private(set) var city = ""
    @Published private(set) var country = ""
    @Published private(set) var researching = false
    @Published private(set) var saved: SavedScams?
    @Published private(set) var lastSource: String?   // where the last research answer ran, for the badge

    private var packCity = ""
    private var packScams: [Scam] = []
    private var naming = false
    private let defaults: UserDefaults
    // Its own key: CityService saves "beacon.city" in another shape (with the country code for the emergency numbers).
    private let cityKey = "beacon.scamcity"
    private static func scamKey(_ name: String) -> String { "beacon.scams.\(name.lowercased())" }

    // Swappable for tests and previews.
    var ask: @Sendable (String) async throws -> AiAnswer = { try await AiModels.ask($0, mode: AiFeatures.cityScams.mode, timeoutSeconds: 60) }
    var online: @MainActor () -> Bool = { AppServices.shared.network.isOnline }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let last = read(SavedCity.self, cityKey) { city = last.name; country = last.country }
        loadSaved()
    }

    // Built-in scams from the city's pack first, then what the model added.
    var scams: [Scam] {
        guard !city.isEmpty else { return [] }
        let researched = saved?.scams ?? []
        return city.caseInsensitiveCompare(packCity) == .orderedSame ? CityScams.merge(packScams, researched) : researched
    }

    var status: String {
        CityScams.status(city: city, researching: researching, savedAt: saved?.savedAt ?? 0, fromMemory: scams.contains { $0.fromMemory })
    }

    // Called when Home shows and when the connection comes back: name the city, then look up its scams.
    func refresh(here: GeoPoint?, pack: SafetyPack) async {
        if packCity.isEmpty { usePack(pack) }
        await name(here: here, pack: pack)
        await research()
    }

    private func usePack(_ pack: SafetyPack) {
        packCity = pack.city
        // The bundled pack carries researched scams for its city (shared/fixtures/rio-lapa-pack.json).
        if let url = Bundle.main.url(forResource: "rio-lapa-pack", withExtension: "json"),
           let data = try? Data(contentsOf: url), let bundled = try? JSONDecoder().decode(PackScams.self, from: data),
           bundled.city == pack.city {
            packScams = bundled.scams
        }
    }

    private func name(here: GeoPoint?, pack: SafetyPack) async {
        let last = read(SavedCity.self, cityKey)
        guard let here else {
            if city.isEmpty { set(city: pack.city, country: pack.country) }
            return
        }
        if let last, here.meters(to: GeoPoint(lat: last.lat, lng: last.lng)) < 20_000 { return }
        guard online(), !naming else { if city.isEmpty { set(city: pack.city, country: pack.country) }; return }
        naming = true
        defer { naming = false }
        let mark = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: here.lat, longitude: here.lng), preferredLocale: Locale(identifier: "en_US")).first
        let found = CityScams.cleanCity(mark?.locality ?? mark?.subAdministrativeArea ?? mark?.administrativeArea ?? "")
        if found.isEmpty {
            if city.isEmpty { set(city: pack.city, country: pack.country) }
            return
        }
        set(city: found, country: mark?.country ?? "")
        write(SavedCity(name: found, country: country, lat: here.lat, lng: here.lng), cityKey)
    }

    private func set(city: String, country: String) {
        guard city != self.city else { return }
        self.city = city
        self.country = country
        loadSaved()
    }

    private func loadSaved() {
        saved = city.isEmpty ? nil : read(SavedScams.self, Self.scamKey(city))
    }

    // Once a day per city, while online: ask the cloud model what it knows, and save it. Marked "not checked".
    func research() async {
        guard !city.isEmpty, !researching else { return }
        let now = Date().timeIntervalSince1970 * 1000
        guard CityScams.needsResearch(saved, now: now, online: online()) else { return }
        let name = city, key = Self.scamKey(city), before = saved
        researching = true
        var tried = before ?? SavedScams()
        tried.triedAt = now
        write(tried, key)
        let feature = AiFeatures.cityScams
        let answer = try? await ask(CityScams.memoryPrompt(city: name, country: country))
        // Logged only when a model answered (as on the web): with no answer nothing new is shown.
        if let answer { AiLog.record(feature: feature.key, source: answer.source, mode: feature.mode.rawValue) }
        let found = CityScams.readResearch(answer?.text, fromMemory: true)
        if !found.isEmpty {
            write(SavedScams(savedAt: Date().timeIntervalSince1970 * 1000, scams: CityScams.merge(found, before?.scams ?? [])), key)
            lastSource = answer?.source
        }
        researching = false
        if name == city { loadSaved() }
    }

    private func read<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(T.self, from: $0) }
    }

    private func write<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }
}

private struct SavedCity: Codable {
    var name: String
    var country: String
    var lat: Double
    var lng: Double
}

private struct PackScams: Decodable {
    var city: String
    var scams: [Scam]

    private enum CodingKeys: String, CodingKey { case city, scams }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        city = try c.decode(String.self, forKey: .city)
        scams = try c.decodeIfPresent([Scam].self, forKey: .scams) ?? []
    }
}

import FirebaseFunctions
import Foundation

// Looks up ANOTHER city's areas to avoid at night for Ask Beacon ("Show me the dangerous areas in Lisbon"):
// finds the city on OpenStreetMap, then asks the researchAreas Cloud Function (backend/functions: travel advice
// and local reports, every area backed by a quote, cached for everyone). iOS twin of findCity and researchAreas
// in web/live/js/areasearch.js. No AI runs on the phone for this. The reading and the wording are in
// Logic/AreaLookup.swift.
// Returns nil whenever it can't run (offline, Firebase off, not signed in yet, the city isn't found, the call
// fails): Ask Beacon then answers as usual. It never makes up an area.
@MainActor
enum CityLookup {
    // `found` is called once the city is known, just before the slow part, so the chat can say what it is doing.
    static func look(question: String, currentCity: String, found: (String) -> Void) async -> CityLook? {
        guard FirebaseSetup.started, AppServices.shared.network.isOnline, let named = AreaLookup.cityAsked(question) else { return nil }
        guard let city = await findCity(named), city.name.lowercased() != currentCity.lowercased() else { return nil }
        guard FirebaseSetup.uid != nil else { FirebaseSetup.signIn(); return nil }
        found(city.name)
        guard let areas = await researchAreas(city: city.name, country: city.country) else { return nil }
        return CityLook(name: city.name, country: city.country, at: city.at, areas: AreaLookup.near(areas, center: city.at))
    }

    // The city she names, found on OpenStreetMap; nil when it isn't a city, town or village, or there's no answer.
    // Only the name she typed is sent, with a plain "Beacon" User-Agent.
    static func findCity(_ name: String) async -> FoundCity? {
        var parts = URLComponents(string: "https://nominatim.openstreetmap.org/search")!
        parts.queryItems = [URLQueryItem(name: "format", value: "jsonv2"), URLQueryItem(name: "limit", value: "1"), URLQueryItem(name: "addressdetails", value: "1"),
                            URLQueryItem(name: "accept-language", value: "en"), URLQueryItem(name: "q", value: name)]
        guard let url = parts.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Beacon", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return AreaLookup.city(fromSearch: data)
    }

    // The first time anyone opens a city the server reads its sources, which can take a few minutes: 200 s.
    private static func researchAreas(city: String, country: String) async -> [ResearchedArea]? {
        let callable = Functions.functions(region: "us-central1").httpsCallable("researchAreas")
        callable.timeoutInterval = 200
        do {
            let result = try await callable.call(["city": city, "country": country])
            return AreaLookup.areas(fromAnswer: result.data)
        } catch {
            SyncLog.note("researchAreas failed: \(error.localizedDescription)")
            return nil
        }
    }
}

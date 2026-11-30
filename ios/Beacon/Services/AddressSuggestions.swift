import MapKit

// Apple's own suggestions while she types an address or a hotel's name, as in Apple Maps. Free, no key; needs a
// connection. What she types goes to Apple, like every other map search. Used by "Type my address" (StayStep).
@MainActor
final class AddressSuggestions: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    struct Suggestion: Identifiable {
        let id: Int
        let completion: MKLocalSearchCompletion
        var title: String { completion.title }
        var subtitle: String { completion.subtitle }
        var label: String { StayPage.suggestionLabel(title: title, subtitle: subtitle) }
    }

    @Published private(set) var found: [Suggestion] = []
    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
    }

    // Places near `here` come first; addresses anywhere else still show.
    func search(_ text: String, near here: GeoPoint?) {
        let query = StayPage.cleaned(text)
        guard query.count >= 3 else { return clear() }
        if let here {
            completer.region = MKCoordinateRegion(center: CLLocationCoordinate2D(latitude: here.lat, longitude: here.lng), latitudinalMeters: 30_000, longitudinalMeters: 30_000)
        }
        completer.queryFragment = query
    }

    func clear() {
        completer.cancel()
        found = []
    }

    // MapKit calls these on the main thread.
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        MainActor.assumeIsolated {
            found = self.completer.results.prefix(4).enumerated().map { Suggestion(id: $0.offset, completion: $0.element) }
        }
    }

    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        MainActor.assumeIsolated { found = [] }   // no connection: she can still type it all
    }
}

import ActivityKit
import Foundation

// What the app hands to its Live Activities. The app and the widget extension both compile this file, and
// nothing else is shared (no App Group, no push): the app writes every word, the extension only draws it.

// The SOS on the Lock Screen and in the Dynamic Island. The words come from SosActivityWording.
struct SosActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var title: String       // "SOS started", then "SOS on"
        var status: String      // what really happened to her text
        var note: String        // one more honest line; may be empty
    }

    var startedAt: Date         // the system counts up from here
}

// A safe walk. The words come from WalkActivityWording.
struct WalkActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable, Sendable {
        var title: String       // "To Hostel Lapa", then "You're at Hostel Lapa"
        var detail: String      // "12 min · 850 m · about 11:52 PM"
        var arrived: Bool       // her GPS was at the destination while Beacon was open
    }

    var startedAt: Date
    var plannedArrival: Date    // startedAt + the route's walking time: an estimate, not her position
}

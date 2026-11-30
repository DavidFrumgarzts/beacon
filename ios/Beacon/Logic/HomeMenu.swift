import Foundation

// Home's bottom bar (web/live/js/app.js `home`): Help and More each open a drawer over the bar, one at a time.
enum HomeDrawer: String, Equatable, Sendable {
    case help, more

    // Tapping a tab opens its drawer; tapping the open one again closes it.
    static func afterTap(_ tapped: HomeDrawer, open: HomeDrawer?) -> HomeDrawer? { open == tapped ? nil : tapped }
}

// What the More drawer lists: everything Home can open that is not on the bar or in Help. One line each.
enum HomeMenu {
    enum Row: String, Equatable, Sendable { case safeWalk, hotel, scams, ai, contacts }

    struct Item: Equatable, Identifiable, Sendable {
        var row: Row
        var label: String
        var id: String { row.rawValue }
    }

    // `savedHotel` is the name of the hotel she checked (nil = none yet); `planning` is "Finding the streets…"
    // while a safe walk is being worked out. "AI in Beacon" is for debugging, so it's hidden unless `showAi`.
    static func more(savedHotel: String?, hasContacts: Bool, planning: String? = nil, showAi: Bool = false) -> [Item] {
        let items = [
            Item(row: .safeWalk, label: planning ?? "Safe walk"),
            Item(row: .hotel, label: savedHotel.flatMap { $0.isEmpty ? nil : $0 } ?? "Check your hotel"),
            Item(row: .scams, label: "Scams here"),
            Item(row: .ai, label: "AI in Beacon"),
            Item(row: .contacts, label: hasContacts ? "Who gets your SOS" : "Add who gets your SOS"),
        ]
        return showAi ? items : items.filter { $0.row != .ai }
    }

    // The place card's two lines: "17ª DP · 250 m" and "Police · open 24 hours".
    static func placeTitle(_ pick: SafePlacePicker.Pick) -> String { "\(pick.place.name) · \(NearbyFeed.distance(pick.meters))" }

    static func placeDetail(_ pick: SafePlacePicker.Pick) -> String {
        let kind = pick.place.kind.prefix(1).uppercased() + pick.place.kind.dropFirst()
        return "\(kind) · \(pick.place.open24h ? "open 24 hours" : "open now")"
    }

    // What the picker's reason says beyond those two lines: the place's note, and "X is closer but closed now."
    // ("" when there is nothing more). The reason always starts with the name, the metres and "Open 24h" / "Open now".
    static func placeExtra(_ pick: SafePlacePicker.Pick) -> String {
        let start = "\(pick.place.name), \(pick.meters) m. " + (pick.place.open24h ? "Open 24h" : "Open now")
        guard pick.reason.hasPrefix(start) else { return "" }
        var rest = String(pick.reason.dropFirst(start.count).drop { $0 == "," || $0 == "." || $0 == " " })
        // Map data often notes "24/7", which the line above already says.
        if rest.hasPrefix("24/7.") { rest = String(rest.dropFirst(5).drop { $0 == " " }) }
        return rest
    }
}

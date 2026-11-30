import Foundation

// PURE LOGIC: the words on the Live Activities (Lock Screen and Dynamic Island). They stay on screen while
// Beacon is closed, when nothing can update them, so they only say what stays true then.
// Tested in LiveActivityTests.

enum SosActivityWording {
    // nil = no SOS is on, so there is no activity. The headline is the SOS screen's own (SosPathWording).
    static func content(phase: IncidentPhase, alertSent: Bool, testMode: Bool, names: [String], messages: MessagesPath, link: LinkPath) -> SosActivityAttributes.ContentState? {
        guard phase == .sosActive else { return nil }
        guard alertSent else {
            return .init(title: "SOS started", status: testMode ? "Test mode: nothing was sent" : "Nothing sent yet", note: "Open Beacon to finish your message.")
        }
        // In test mode no text goes out, but with Firebase on the live link is still saved. Then "nothing" would be wrong.
        if testMode {
            return .init(title: "SOS on", status: link == .off ? "Test mode: nothing was sent" : "Test mode: no text was sent",
                         note: link == .off ? "No texts, calls or live link." : note(link))
        }
        return .init(title: "SOS on", status: SosPathWording.summarize(names: names, messages: messages, link: link).headline, note: note(link))
    }

    // Never "up to date": location is only read while Beacon is open, so that could go wrong a minute later.
    private static func note(_ link: LinkPath) -> String {
        switch link {
        case .off: "Family can't follow you live."
        case .upToDate: "Location updates go out only while Beacon is open."
        case .savedOnPhone, .waitingForFirstConnection: "Live link saved on your phone. Open Beacon when you have signal."
        case .failed: "The live link couldn't update. Open Beacon."
        }
    }
}

enum WalkActivityWording {
    static let arrivedMeters: Double = 60   // the same distance at which planWalk says "You're already there."

    // She is there only when a good GPS reading says so.
    static func hasArrived(fix: LocationFix?, at place: GeoPoint, since start: Millis) -> Bool {
        guard let fix, fix.takenAtMillis >= start, let accuracy = fix.accuracyMeters, accuracy <= arrivedMeters else { return false }
        return fix.point.meters(to: place) < arrivedMeters
    }

    static func content(to name: String, minutes: Int, metres: Int, arriveText: String, arrived: Bool) -> WalkActivityAttributes.ContentState {
        arrived ? .init(title: "You're at \(name)", detail: "Open Beacon to end the walk.", arrived: true)
                : .init(title: "To \(name)", detail: "\(minutes) min · \(NearbyFeed.distance(metres)) · about \(arriveText)", arrived: false)
    }
}

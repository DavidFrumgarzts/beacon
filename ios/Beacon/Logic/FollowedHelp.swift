import Foundation

// PURE LOGIC, no AI: "I think I'm being followed" in Ask Beacon. She shouldn't have to read a chat answer,
// so Ask Beacon opens the map with the walk to a police station. Tested in FollowedHelpTests.
enum FollowedHelp {
    // A police station is worth walking a bit further for, but not past this: then the nearest open place wins.
    static let maxPoliceMetres = 1000

    private static let now = #"\b(?:being|getting) followed\b|\bfollowing (?:me|us)\b|\b(?:keeps|won't stop) following\b"#
    // Not happening now: "I'm not being followed", "What do I do if I'm being followed?", "I was being followed".
    private static let notNow = #"\b(?:not|isn't|aren't|nobody|no one|if|was|were|stopped|yesterday|last night|earlier)\b"#

    static func isFollowed(_ text: String) -> Bool {
        let t = Destination.bare(text)
        return has(now, t) && !has(notNow, t)
    }

    // The nearest open police station within a short walk; otherwise the nearest open place. nil = none saved near her.
    static func pick(here: GeoPoint, places: [SafePlace], hour: Int) -> SafePlacePicker.Pick? {
        let police = SafePlacePicker.pick(here: here, places: places.filter { $0.kind.lowercased().contains("police") }, hour: hour)
        let pick = police.flatMap { $0.meters <= maxPoliceMetres ? $0 : nil } ?? SafePlacePicker.pick(here: here, places: places, hour: hour)
        return pick.flatMap { $0.meters <= Destination.maxWalkMetres ? $0 : nil }
    }

    // Shown at once, and all she has if the route can't be found (no signal). It names no streets.
    static func text(_ pick: SafePlacePicker.Pick, police: String) -> String {
        "Go to \(pick.place.name). It is \(NearbyFeed.distance(pick.meters)) away and \(pick.place.open24h ? "open 24 hours" : "open now"). Police: \(police)."
    }

    private static func has(_ pattern: String, _ text: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

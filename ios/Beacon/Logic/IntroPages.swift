import Foundation

// PURE LOGIC: the four picture screens a new user swipes through before setup, as plain data, and the
// small sums that follow her finger (which tints to blend, how far each picture layer slides).
// A screen asks for what it needs right there: the first for her location, the last leads into adding her people.
// Port of web/live/js/intro.js: same words, same order, same numbers. The screen is Features/Onboarding/IntroScreen.swift.
// Tested in IntroPagesTests.

// A screen's soft background color. Red is ONLY for the SOS screen. The colors are in Design/Colors.swift.
enum IntroTint: Sendable { case blue, amber, green, red }

// What a screen asks her for with its button.
enum IntroNeed: Sendable { case location, people }

// A picture is up to three transparent layers stacked exactly: things, other people, the traveler.
enum IntroLayer: String, CaseIterable, Sendable {
    case objects, people, traveler

    // Extra sideways slide while she swipes, as a share of the screen's width per page of offset.
    var speed: Double {
        switch self {
        case .objects: 0
        case .people: 0.22
        case .traveler: 0.42
        }
    }

    // The layers arrive one after another the first time a screen shows (seconds).
    var fadeDelay: Double {
        switch self {
        case .objects: 0
        case .people: 0.12
        case .traveler: 0.24
        }
    }
}

struct IntroPage: Equatable, Sendable {
    var art: String             // the picture's name: "1-walk"
    var layers: [IntroLayer]    // back to front
    var tint: IntroTint
    var title: String           // two lines
    var text: String
    var description: String     // what the picture shows, read by VoiceOver
    var ask: String? = nil      // the button's words when the screen asks for something; nil = the plain next arrow
    var needs: IntroNeed? = nil

    // The asset catalog name of one layer: "intro_1_walk_traveler" (copied in by ios/scripts/sync-intro.sh).
    func imageName(_ layer: IntroLayer) -> String { "intro_\(art.replacingOccurrences(of: "-", with: "_"))_\(layer.rawValue)" }
}

enum IntroPages {
    static let all: [IntroPage] = [
        IntroPage(art: "1-walk", layers: [.objects, .people, .traveler], tint: .blue, title: "Walk back\nthe safe way",
                  text: "Beacon marks the areas to avoid at night and walks you around them, on busy, lit streets.",
                  description: "A traveler walks along a lit street; a dotted route curves around a red area.", ask: "Allow location", needs: .location),
        IntroPage(art: "2-nosignal", layers: [.objects, .people, .traveler], tint: .amber, title: "Help that works\nwith no signal",
                  text: "Police, hospitals and the way there are saved on your phone before you need them.",
                  description: "She checks her phone at a bus stop with no signal; a big phone shows the saved way to a hospital."),
        IntroPage(art: "4-sos", layers: [.objects, .people, .traveler], tint: .red, title: "One hold\nsends your SOS",
                  text: "Your location goes to the people you trust, and the police number is one tap away.",
                  description: "She holds up her phone beside a big SOS button; her people and an officer hurry to her."),
        IntroPage(art: "3-people", layers: [.objects, .people], tint: .green, title: "Your people can\ncheck on you",
                  text: "They ask how you are. Beacon answers for you with where you are, even when you can't.",
                  description: "Her parents at home look at a phone together.", ask: "Add your people", needs: .people),
    ]

    static var last: Int { all.count - 1 }

    // Shown under the text for a moment when she says no to location (or it is already off); then the intro goes on.
    static let locationOffNote = "Location is off. You can turn it on later in Settings."
    static let noteSeconds = 1.8

    // The page she is on (or nearest to), for a scroll position counted in pages (1.5 = halfway from the second to the third).
    static func page(at scroll: Double) -> Int { min(last, max(0, Int(scroll.rounded()))) }

    // The background while she swipes: `share` of the way from page `from`'s tint to page `to`'s.
    static func blend(at scroll: Double) -> (from: Int, to: Int, share: Double) {
        let from = min(last, max(0, Int(scroll.rounded(.down))))
        return (from, min(last, from + 1), min(1, max(0, scroll - Double(from))))
    }

    // How far a layer of page `page` is moved sideways, in points. Zero when the page is centered.
    static func slide(_ layer: IntroLayer, page: Int, scroll: Double, width: Double) -> Double {
        (Double(page) - scroll) * layer.speed * width
    }

    // Pages in view right now (even partly). A page's picture fades in once, the first time it is in view.
    static func inView(at scroll: Double) -> [Int] { all.indices.filter { abs(Double($0) - scroll) < 1 } }
}

import Foundation

// PURE LOGIC: her people in setup, one question per screen, as plain data: which question comes next, the
// words on each, and what it says when an answer can't be used.
// Port of `people()` in web/live/js/onboard.js: same order, headlines, placeholders and buttons. The lines the
// website keeps only in code (never shown under a headline) are left out here too.
// The screen is Features/Onboarding/PeopleStep.swift. Tested in PeoplePageTests.

// me (her first name) -> who (their name) -> phone (their number) -> list (who is added, the family link).
enum PeopleQuestion: String, CaseIterable, Sendable { case me, who, phone, list }

enum PeoplePage {
    static let art = "6-family"
    static let imageName = "intro_6_family"     // one whole picture (copied in by ios/scripts/sync-intro.sh)
    static let tint = IntroTint.green
    static let description = "The traveler in a hug with her mother and father, a dog beside them."

    // Where setup's people step opens: her name first; then the list if someone is already added.
    static func first(name: String, contacts: Int) -> PeopleQuestion {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .me : contacts > 0 ? .list : .who
    }

    // After her name: on to the first person, or back to the list when there already is one.
    static func afterName(contacts: Int) -> PeopleQuestion { contacts > 0 ? .list : .who }

    // The plain "Back" under a question; her name and the list have none.
    static func back(_ question: PeopleQuestion) -> PeopleQuestion? {
        switch question {
        case .who: .me
        case .phone: .who
        case .me, .list: nil
        }
    }

    // The headline, two lines. `their` is the person being added ("Mom").
    static func title(_ question: PeopleQuestion, their: String = "") -> String {
        switch question {
        case .me: "First, what's\nyour name?"
        case .who: "Who should\nhear from you?"
        case .phone: "What's \(their)'s\nnumber?"
        case .list: "Your people"
        }
    }

    static func placeholder(_ question: PeopleQuestion) -> String {
        switch question {
        case .me: "Your first name"
        case .who: "Their name, e.g. Mom"
        case .phone: "Phone with country code, e.g. +972…"
        case .list: ""
        }
    }

    // What VoiceOver calls the field.
    static func fieldLabel(_ question: PeopleQuestion) -> String {
        switch question {
        case .me: "Your first name"
        case .who: "Their name"
        case .phone: "Their phone number"
        case .list: ""
        }
    }

    static func button(_ question: PeopleQuestion, their: String = "") -> String {
        switch question {
        case .me, .who: "Next"
        case .phone: "Add \(their)"
        case .list: "Continue"
        }
    }

    // Why an answer wasn't taken; nil when it is fine.
    static func problem(_ question: PeopleQuestion, answer: String) -> String? {
        let typed = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        switch question {
        case .me: return typed.isEmpty ? "Type your first name." : nil
        case .who: return typed.isEmpty ? "Type their name, like Mom." : nil
        case .phone: return PhoneNumber.isValid(typed) ? nil : "Type the number with + and the country code, like +1 212 555 0100."
        case .list: return nil
        }
    }

    static let pick = "Choose from contacts"    // iOS's own contact picker: Beacon gets only the person picked
    static let back = "Back"
    static let remove = "Remove"
    static func familyTitle(_ names: [String]) -> String { "Send \(Names.join(names)) the Beacon Family app" }
    static let textLink = "Text them the link"
    static let copyLink = "Copy the link"
    static let copied = "Copied. Paste it in a message to them."
    static let more = "Add another person"
}

// "Getting <city> ready", setup's last screen (the website's `ready()`): the same picture screen, amber.
enum ReadyPage {
    static let art = "7-city"
    static let imageName = "intro_7_city"
    static let tint = IntroTint.amber
    static let description = "The traveler walks down a street with a hospital, a police station and a home, and a signpost pointing to each."

    static func title(city: String) -> String { "Getting\n\(city.isEmpty ? "your city" : city) ready" }
    static func button(city: String) -> String { city.isEmpty ? "Start exploring" : "Start exploring \(city)" }
    static let locationOff = "Turn on location so Beacon knows which city you're in."
}

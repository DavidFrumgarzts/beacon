import Foundation

// The text that carries the family link, and making the link. Shared by the Family screen and setup's
// "Your people" list, so both send the same words.
@MainActor
enum FamilyLinkText {
    enum Outcome: Equatable { case text(String), problem(String) }

    // Makes the link (IncidentSync+FamilyLink.swift) and wraps it in the text; or says why there is no link.
    static func make() -> Outcome {
        let services = AppServices.shared
        let name = services.store.profile.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let here = services.help(at: services.location.lastFix?.point).pack
        switch services.sync.makeFamilyLink(name: name, city: here.city, country: here.country) {
        case .off: return .problem("This phone isn't connected to Beacon's server yet, so there is no link to send.")
        case .needsConnection: return .problem("Beacon needs a connection once to make the link.")
        case .ready(let link):
            services.family.linkChanged()
            let who = name.isEmpty ? "I" : name, verb = name.isEmpty ? "am" : "is"
            return .text("\(who) added you to Beacon. Open this to see how \(who) \(verb) any time, and tap \"Get alerts on this phone\": \(link)")
        }
    }
}

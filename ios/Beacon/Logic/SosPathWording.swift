import Foundation

// What happened to the push alert (Services/FamilyAlerts.swift). "sent" counts the phones the push service
// accepted it for; nobody can tell Beacon whether it was seen.
enum AlertPath: Equatable, Sendable { case notSent, sending, sent(Int), waiting, nobody, testMode }

// What happened to the live link (the incident and its location updates in Firestore).
// off: nothing can be saved online (Firebase is off), so family can't follow her.
enum LinkPath: Equatable, Sendable { case off, upToDate, savedOnPhone, waitingForFirstConnection, failed }

// PURE LOGIC: the honest words on the iOS "SOS sent" screen. The iPhone has two paths (the push alert and the
// live link), and this says plainly which one worked. It never says a contact "knows". Tested in SosWordingTests.
enum SosPathWording {
    struct Summary: Equatable, Sendable {
        var headline: String
        var lines: [String]
        var sent: Bool          // true only once at least one phone was sent the alert
    }

    static func summarize(names: [String], alert: AlertPath, link: LinkPath) -> Summary {
        let people = Names.join(names)
        var headline: String
        var lines: [String]
        if names.isEmpty {
            headline = "No one to send to yet"
            lines = ["Add a trusted contact, and call the police if you are in danger."]
        } else {
            switch alert {
            case .sent(let count) where count > 0:
                headline = "Alert sent to \(count) \(count == 1 ? "phone" : "phones")"
                lines = ["Beacon can't tell if it was seen."]
            case .notSent, .sending:
                headline = "Sending your SOS"
                lines = ["Beacon is sending an alert to \(people)."]
            case .waiting:
                headline = "Not sent yet"
                lines = ["It needs internet. Keep Beacon open: it sends by itself when you're back online. If you have phone signal, call now."]
            case .sent, .nobody:
                headline = "Your SOS didn't reach anyone"
                lines = ["Your people may not have turned on Beacon alerts. Call them, or the number below."]
            case .testMode:
                headline = "Test mode: nothing was sent"
                lines = ["Outside test mode, an alert goes to \(people) if they turned on Beacon alerts."]
            }
        }
        switch link {
        case .off: lines.append("Live link isn't available. Family can't follow you live.")
        case .upToDate: lines.append("Live link is up to date.")
        case .savedOnPhone: lines.append("Saved on your phone. The live link updates when you have signal.")
        case .waitingForFirstConnection: lines.append("Saved on your phone. There is no live link yet.")
        case .failed: lines.append("The live link couldn't update. Family may not see where you are.")
        }
        var sent = false
        if case .sent(let count) = alert { sent = count > 0 && !names.isEmpty }
        return Summary(headline: headline, lines: lines, sent: sent)
    }

    // After the SOS has ended: what happened to the "it's over" alert.
    static func ended(_ alert: AlertPath) -> String {
        switch alert {
        case .sent(let count) where count > 0: "Alert sent: your SOS is over."
        case .sending: "Telling your people it's over…"
        case .waiting: "The alert that it's over sends when you're back online. Call your people to tell them."
        case .testMode: "Test mode: the alert that it's over was not sent."
        case .notSent, .sent, .nobody: "The alert that it's over didn't reach anyone. Call your people to tell them."
        }
    }
}

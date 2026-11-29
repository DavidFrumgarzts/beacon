@preconcurrency import FirebaseFirestore
import Foundation

// Her trip and one family link, made before any SOS, so trusted people can ask "How is she?" and turn on
// alerts. The same documents as the web app's checkinLink() (web/live/js/answering.js) and firestore.rules:
// trips/{tripId} and shares/{shareId}, written together so the share's "owns the trip" check passes.
extension IncidentSync {
    enum LinkResult: Equatable { case ready(String), off, needsConnection }

    // The link to send. Firebase off (no GoogleService-Info.plist): .off. Never signed in yet: .needsConnection.
    // With no signal the write waits on this phone (Firestore keeps it) and goes when signal is back.
    func makeFamilyLink(name: String, city: String, country: String) -> LinkResult {
        guard FirebaseSetup.started else { return .off }
        guard let uid = FirebaseSetup.uid else { FirebaseSetup.signIn(); return .needsConnection }
        let link = familyLink
        guard !tripCreated else { return .ready(link) }
        let db = Firestore.firestore(), now = Clock.nowMillis, batch = db.batch()
        let tripId = self.tripId, shareId = self.shareId
        batch.setData(["ownerUid": uid, "travelerName": name, "city": city, "country": country, "packId": NSNull(), "platform": "ios", "createdAtMillis": now],
                      forDocument: db.collection("trips").document(tripId), merge: true)
        batch.setData(["tripId": tripId, "ownerUid": uid, "contactLabel": "Trusted people", "travelerName": name, "createdAtMillis": now, "revoked": false],
                      forDocument: db.collection("shares").document(shareId), merge: true)
        batch.commit { error in
            let problem = error?.localizedDescription
            Task { @MainActor in
                if let problem { SyncLog.refused("trips/\(SyncLog.short(tripId)) + shares/\(SyncLog.short(shareId))", problem) }
                else { SyncLog.accepted("trips/\(SyncLog.short(tripId)) + shares/\(SyncLog.short(shareId))"); self.tripCreated = true }
            }
        }
        return .ready(link)
    }

    // "Turn off their link": the old link stops working for everyone (the rules refuse it), and the next
    // link is a new trip with a new key.
    func turnOffFamilyLink() {
        if tripCreated, FirebaseSetup.started, FirebaseSetup.uid != nil {
            let shareId = self.shareId
            Firestore.firestore().collection("shares").document(shareId).updateData(["revoked": true]) { error in
                let problem = error?.localizedDescription
                Task { @MainActor in if let problem { SyncLog.refused("shares/\(SyncLog.short(shareId)) off", problem) } else { SyncLog.accepted("shares/\(SyncLog.short(shareId)) off") } }
            }
        }
        ["tripId", "shareId", "linkKey", "tripCreated", "familyLinkSentAt"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
        objectWillChange.send()
    }

    // When she last sent the link (nil = never), for the share card.
    var familyLinkSentAt: Date? {
        get { UserDefaults.standard.object(forKey: "familyLinkSentAt") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "familyLinkSentAt"); objectWillChange.send() }
    }
}

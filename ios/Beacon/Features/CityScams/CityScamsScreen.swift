import SwiftUI

// Scams travelers report in the city you're in (Figma "iPhone · Scams in a city"): a line saying where the
// list comes from, then one card per scam. Saved on the phone, so it works with no signal.
struct CityScamsScreen: View {
    @EnvironmentObject private var packs: PackStore
    @EnvironmentObject private var location: LocationService
    @ObservedObject private var store = CityScamStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let scams = store.scams
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(title: store.city.isEmpty ? "Scams here" : "Scams in \(store.city)") { dismiss() }
                HStack(alignment: .center, spacing: 8) {
                    if store.researching { ProgressView().controlSize(.small) }
                    Text(store.status).style(.small).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                WithDetails(about: "Is this legit?", text: "Check a photo against these scams") {
                    NavigationLink(value: Route.scan) { CheckPhotoRow() }.buttonStyle(PictureButtonStyle())
                }
                if scams.isEmpty && !store.researching {
                    WhiteCard {
                        Text(store.city.isEmpty ? "Beacon doesn't know which city you're in yet. Turn on location." : "Nothing saved for \(store.city) yet. Go online once so Beacon can look it up.")
                            .style(.body).fixedSize(horizontal: false, vertical: true)
                    }
                }
                VStack(spacing: BeaconSpacing.cards) {
                    ForEach(scams) { scam in
                        NavigationLink(value: Route.scam(scam)) { ScamRow(scam: scam) }.buttonStyle(PictureButtonStyle())
                    }
                }
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .refreshable { await store.refresh(here: location.lastFix?.point, pack: packs.pack) }
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task { await store.refresh(here: location.lastFix?.point, pack: packs.pack) }
    }
}

// Opens "Is this legit?" (Features/Scan).
private struct CheckPhotoRow: View {
    var body: some View {
        HStack(spacing: 12) {
            IconTile(systemName: "camera")
            Text("Is this legit?").style(.label)
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(BeaconColors.textMuted).accessibilityHidden(true)
        }
        .padding(14)
        .accessibilityElement(children: .combine)
    }
}

private struct ScamRow: View {
    var scam: Scam

    var body: some View {
        HStack(spacing: 12) {
            IconTile(systemName: ScamLook.icon(scam.kind), tint: BeaconColors.amber, background: BeaconColors.amberTint)
            VStack(alignment: .leading, spacing: 2) {
                Text(scam.title).style(.label).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if !scam.where.isEmpty { Text(scam.where).style(.small).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true) }
                Text(scam.fromMemory ? "\(scam.level) · Not checked against reports" : scam.level)
                    .style(.inter(13, 500, .footnote, color: scam.avoid ? BeaconColors.amber : BeaconColors.textMuted))
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(BeaconColors.textMuted).accessibilityHidden(true)
        }
        .padding(14)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows what to do")
    }
}

// One scam (Figma "iPhone · Scam detail"): how bad, where, what happens, what it looks like, what to do,
// and where the warning comes from. What reports say and the links to the sources open when she taps them
// (what reports say stays in view when there is no "What happens").
struct ScamDetailScreen: View {
    var scam: Scam
    @ObservedObject private var store = CityScamStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(title: scam.title) { dismiss() }
                HStack(spacing: 10) {
                    IconTile(systemName: ScamLook.icon(scam.kind), tint: BeaconColors.amber, background: BeaconColors.amberTint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(scam.level).style(.label, color: scam.avoid ? BeaconColors.amber : BeaconColors.text)
                        if !scam.where.isEmpty { Text(scam.where).style(.small).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                .accessibilityElement(children: .combine)
                if !scam.whatHappens.isEmpty { section("What happens") { Text(scam.whatHappens).style(.body) } }
                if scam.whatHappens.isEmpty {
                    if !scam.travelersSay.isEmpty { section("Reports say") { Text(scam.travelersSay).style(.body) } }
                } else if !scam.travelersSay.isEmpty {
                    WhiteCard {
                        WithDetails(about: "Reports say", tapRow: true) {
                            Text("Reports say").style(.heading)
                        } details: {
                            Text(scam.travelersSay).style(.body).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                if !scam.looksLike.isEmpty {
                    section("Looks like") {
                        ForEach(scam.looksLike, id: \.self) { sign in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text("•").style(.body)
                                Text(sign.prefix(1).uppercased() + sign.dropFirst()).style(.body)
                            }
                        }
                    }
                }
                WhiteCard {
                    HStack(alignment: .top, spacing: 12) {
                        IconTile(systemName: "checkmark")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("What to do").style(.label)
                            Text(scam.whatToDo).style(.body).fixedSize(horizontal: false, vertical: true)
                            if !scam.saferOption.isEmpty { Text("Safer: \(scam.saferOption)").style(.small).padding(.top, 4) }
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
                if links.isEmpty { origin } else {
                    WithDetails(about: "the sources", tapRow: true) { origin } details: {
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(links, id: \.self) { url in
                                Link(destination: url) {
                                    Label(url.host() ?? url.absoluteString, systemImage: "link").style(.small, color: BeaconColors.primary)
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var links: [URL] { scam.sources.compactMap { URL(string: $0) }.filter { $0.scheme == "https" } }

    // Always in view: it says when a scam was not checked against reports.
    private var origin: some View {
        Text(CityScams.origin(scam, city: store.city)).style(.small).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        let inner = content()
        return WhiteCard {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).style(.heading)
                inner.fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

enum ScamLook {
    static func icon(_ kind: String) -> String {
        switch kind {
        case "Money": "banknote"
        case "Taxi": "car"
        case "Tour": "map"
        case "Shop": "bag"
        case "Ticket": "ticket"
        default: "exclamationmark.triangle"
        }
    }
}

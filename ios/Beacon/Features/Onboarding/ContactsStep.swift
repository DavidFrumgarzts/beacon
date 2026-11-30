import SwiftUI

// Who gets the SOS, opened from More on Home: the people, a form to add one, her own name and how messages
// refer to her, and whether "I'm OK" includes where she is. (In setup the same people are asked for one
// question at a time: PeopleStep.swift.)
struct ContactsScreen: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: LocalStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                ScreenHeader(title: "Who gets your SOS") { dismiss() }
                Text("Only these people see your exact location, and only in an SOS, or in an \"I'm OK\" if you turned that on.").style(.small)
                    .fixedSize(horizontal: false, vertical: true)
                ContactsEditor()
                // Optional: let "I'm OK" include where she is. Off by default; an SOS always includes it.
                WhiteCard(padding: 14) {
                    Toggle(isOn: $store.shareLocationOnCheckIn) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Add my location to \"I'm OK\"").style(.label)
                            Text("Only when you tap it. Beacon shares where you are only in an SOS or a Safe Walk you start.").style(.small).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .toggleStyle(PictureToggleStyle())
                }
            }
            .padding(.horizontal, BeaconSpacing.sheet).padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(BeaconColors.background.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
    }
}

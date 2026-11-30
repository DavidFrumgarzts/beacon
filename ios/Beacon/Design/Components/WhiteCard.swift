import SwiftUI

// The white rounded card used for most blocks (feature rows, contacts, answers), in the picture look:
// flat white with a dark outline, no shadow. A card she can press is a button with PictureButtonStyle instead.
struct WhiteCard<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .pictureBox(BeaconRadius.card)
    }
}

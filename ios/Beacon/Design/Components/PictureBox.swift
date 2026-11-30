import SwiftUI

// The picture look for boxes and buttons (web/live/live.css "The picture look"): a 2 pt dark outline and flat
// color, drawn like the onboarding pictures. Anything she can press stands on a solid 3 pt dark step and sinks
// onto it while pressed. No blur, no gradients.
enum PictureLook {
    static let outline: CGFloat = 2
    static let step: CGFloat = 3
}

extension View {
    // A box she reads: fill and outline, no step.
    func pictureBox(_ radius: CGFloat, fill: Color = BeaconColors.surface) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(fill, in: shape).overlay(shape.strokeBorder(BeaconColors.text, lineWidth: PictureLook.outline).allowsHitTesting(false))
    }
}

// A box she presses: the same, standing on the step.
struct PictureButtonStyle: ButtonStyle {
    var radius: CGFloat = BeaconRadius.card
    var fill: Color = BeaconColors.surface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        configuration.label
            .pictureBox(radius, fill: fill)
            .offset(y: configuration.isPressed && !reduceMotion ? 2 : 0)
            .background(shape.fill(BeaconColors.text).offset(y: PictureLook.step))
            .padding(.bottom, PictureLook.step)
            .contentShape(shape)
    }
}

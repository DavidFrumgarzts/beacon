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
    func pictureBox(_ radius: CGFloat, fill: Color = BeaconColors.surface, line: Color = BeaconColors.text) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background(fill, in: shape).overlay(shape.strokeBorder(line, lineWidth: PictureLook.outline).allowsHitTesting(false))
    }

    // A box she types in: white, outlined, at least one comfortable line tall.
    func fieldBox(_ radius: CGFloat = BeaconRadius.field) -> some View {
        padding(.horizontal, 16).frame(minHeight: 52).pictureBox(radius)
    }

    // A box that is not a button but stands on the step anyway (the chat's Ask box).
    func pictureStep(_ radius: CGFloat) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(BeaconColors.text).offset(y: PictureLook.step))
            .padding(.bottom, PictureLook.step)
    }
}

// A box she presses: the same, standing on the step.
struct PictureButtonStyle: ButtonStyle {
    var radius: CGFloat = BeaconRadius.card
    var fill: Color = BeaconColors.surface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    // A button that is off has no step: it can't be pressed.
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        configuration.label
            .pictureBox(radius, fill: fill)
            .offset(y: configuration.isPressed && !reduceMotion ? 2 : 0)
            .background(shape.fill(BeaconColors.text).offset(y: PictureLook.step).opacity(isEnabled ? 1 : 0))
            .padding(.bottom, PictureLook.step)
            .contentShape(shape)
    }
}

// An on/off switch drawn the same way (web/live/live.css ".switch"): an outlined track, blue when on, and an
// outlined white knob. VoiceOver still reads it as a switch.
struct PictureToggleStyle: ToggleStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label.frame(maxWidth: .infinity, alignment: .leading)
                Capsule().fill(configuration.isOn ? BeaconColors.primary : BeaconColors.surfaceAlt)
                    .overlay(Capsule().strokeBorder(BeaconColors.text, lineWidth: PictureLook.outline))
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(BeaconColors.surface).overlay(Circle().strokeBorder(BeaconColors.text, lineWidth: PictureLook.outline))
                            .frame(width: 31, height: 31)
                    }
                    .frame(width: 51, height: 31)
                    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: configuration.isOn)
            }
            .frame(minHeight: BeaconSize.minTap)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

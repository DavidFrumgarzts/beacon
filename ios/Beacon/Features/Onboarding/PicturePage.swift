import SwiftUI

// One picture screen of setup, after the intro (the website's `page()` in web/live/js/onboard.js): a soft
// full-screen tint, the intro's flat shapes, one whole picture, then whatever the screen asks, in the text's column.
// Used by her people, "Where are you staying?" and "Getting <city> ready".
// The picture fades in once. It shrinks while the keyboard is up (`compact`) so the question and its button stay
// in view, and gives a small bounce each time `cheer` changes (a person was added). Reduce Motion: neither.
struct PicturePage<Content: View>: View {
    var tint: IntroTint
    var imageName: String
    var description: String         // what the picture shows, read by VoiceOver
    var compact = false
    var cheer = 0
    var artMax: CGFloat = 300       // the website's sizes
    @ViewBuilder var content: () -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    art
                        .frame(minHeight: compact ? 90 : min(170, geo.size.height * 0.26), maxHeight: artMax)
                        .frame(maxHeight: .infinity, alignment: .bottom)
                        .padding(.horizontal, IntroLayout.artSide).padding(.top, compact ? 8 : IntroLayout.artTop)
                    VStack(alignment: .leading, spacing: 0, content: content)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, IntroLayout.side)
                }
                .padding(.bottom, compact ? 56 : 20)   // while typing, the keyboard's Done key floats under the button, not on it
                .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .background(tint.color.ignoresSafeArea())
        .onAppear {
            if reduceMotion { shown = true } else { withAnimation(.easeOut(duration: 0.45)) { shown = true } }
        }
    }

    private struct Bounce { var scale: CGFloat = 1; var lift: CGFloat = 0 }

    // The shapes with the picture on top. VoiceOver reads it as one image.
    private var art: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                IntroShapes(color: tint.shapeColor, mirrored: false, size: geo.size)
                Image(decorative: imageName).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxWidth: geo.size.width, maxHeight: geo.size.height * 0.92)
                    .padding(.bottom, geo.size.height * 0.08)
                    .opacity(shown ? 1 : 0)
                    // The website's "cheer": up to 1.06 and 6 pt higher at a third of 0.7 s, then back.
                    .keyframeAnimator(initialValue: Bounce(), trigger: reduceMotion ? 0 : cheer) { picture, now in
                        picture.scaleEffect(now.scale).offset(y: now.lift)
                    } keyframes: { _ in
                        KeyframeTrack(\.scale) { CubicKeyframe(1.06, duration: 0.245); CubicKeyframe(1, duration: 0.455) }
                        KeyframeTrack(\.lift) { CubicKeyframe(-6, duration: 0.245); CubicKeyframe(0, duration: 0.455) }
                    }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
        .accessibilityAddTraits(.isImage)
    }
}

// The headline on a picture screen.
struct PictureHeadline: View {
    var text: String

    var body: some View {
        Text(text).style(IntroLook.headline).lineLimit(4).minimumScaleFactor(0.7).fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

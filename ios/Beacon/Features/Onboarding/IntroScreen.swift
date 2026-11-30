import SwiftUI

// The first thing a new user sees (Figma "Beacon onboarding (new look)", section "Onboarding v2, tinted"):
// four picture screens she swipes through. Each has a soft full-screen tint, flat shapes and a big picture,
// a bold headline and one line under it, Skip or back at the bottom left and a square next button at the bottom right.
// A screen that needs something asks right there, in words on a wide button: the first asks iOS for her location
// (and goes on whatever she answers), the last leads into adding her people.
// While she swipes, the tint blends into the next one and each picture's layers slide at different speeds.
// The pages, words and speeds are in Logic/IntroPages.swift; sizes and positions are the website's (web/live/live.css, "The intro").
struct IntroScreen: View {
    var startPage = 0           // the last page when she comes back from setup
    var onDone: () -> Void      // after the last screen: on to adding her people
    var onSkip: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @EnvironmentObject private var location: LocationService
    @State private var position = ScrollPosition(idType: Int.self)
    @State private var scroll: Double = 0       // where she is, in pages: 1.5 = halfway from the second to the third
    @State private var shown: Set<Int> = []     // pages whose picture has faded in
    @State private var asking = false           // iOS's location question is up
    @State private var locationNote = ""        // "Location is off…", for a moment, on the screen that asked

    private let pages = IntroPages.all
    private var page: Int { IntroPages.page(at: scroll) }

    var body: some View {
        GeometryReader { geo in
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(pages.indices, id: \.self) { index in
                        IntroPageView(page: pages[index], index: index, scroll: scroll, width: geo.size.width, note: pages[index].needs == .location ? locationNote : "",
                                      shown: reduceMotion || shown.contains(index), still: reduceMotion)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped()
                            .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition($position)
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Double.self) { $0.containerSize.width > 0 ? $0.contentOffset.x / $0.containerSize.width : 0 } action: { _, now in
                scroll = now
                shown.formUnion(IntroPages.inView(at: now))
            }
        }
        .overlay(alignment: .bottom) { foot }
        .ignoresSafeArea(edges: .bottom)
        .background(background.ignoresSafeArea())
        .onChange(of: location.status) {
            if asking, location.status != .notDetermined { asking = false; answered(on: page) }
        }
        .onAppear {
            if startPage > 0 { position.scrollTo(id: startPage); scroll = Double(startPage) }
            shown.formUnion(IntroPages.inView(at: Double(startPage)))
        }
    }

    // The next page's tint laid over this one's, more of it the further she has swiped.
    private var background: some View {
        let blend = IntroPages.blend(at: scroll)
        return pages[blend.from].tint.color.overlay(pages[blend.to].tint.color.opacity(blend.share))
    }

    private var foot: some View {
        HStack {
            Button { page > 0 ? go(to: page - 1) : onSkip() } label: {
                Group {
                    if page > 0 { IntroChevron(back: true).frame(width: 24, height: 24) } else { Text("Skip").beaconFont(.label) }
                }
                .foregroundStyle(BeaconColors.text)
                .frame(minWidth: BeaconSize.minTap, minHeight: BeaconSize.minTap, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(page > 0 ? "Back" : "Skip")
            Spacer()
            // The plain square arrow, or a wide button with the words when this screen asks for something.
            Button(action: nextTapped) {
                HStack(spacing: 8) {
                    if let ask = pages[page].ask { Text(ask).style(.label, color: .white).lineLimit(1) }
                    IntroChevron(back: false).frame(width: 24, height: 24).foregroundStyle(.white)
                }
                .padding(.leading, pages[page].ask == nil ? 0 : 22).padding(.trailing, pages[page].ask == nil ? 0 : 16)
                .frame(minWidth: BeaconSize.button, minHeight: BeaconSize.button)
                .background(BeaconColors.primary)
                .clipShape(RoundedRectangle(cornerRadius: BeaconRadius.button, style: .continuous))
                .opacity(asking ? 0.6 : 1)
            }
            .disabled(asking)
            .accessibilityLabel(pages[page].ask ?? "Next")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, IntroLayout.side).padding(.bottom, IntroLayout.footBottom)
    }

    private func forward() { page >= IntroPages.last ? onDone() : go(to: page + 1) }

    // The first screen asks iOS for her location on the spot. Whatever she answers, the intro goes on.
    private func nextTapped() {
        guard pages[page].needs == .location else { return forward() }
        if location.status == .notDetermined { asking = true; location.askPermission() } else { answered(on: page) }
    }

    // Location is off: say so under the text for a moment, then go on (unless she has already moved).
    private func answered(on index: Int) {
        if location.allowed { return forward() }
        locationNote = IntroPages.locationOffNote
        Task {
            try? await Task.sleep(for: .seconds(IntroPages.noteSeconds))
            if page == index { forward() }
        }
    }

    private func go(to index: Int) {
        if reduceMotion { position.scrollTo(id: index) } else { withAnimation(.easeInOut(duration: 0.35)) { position.scrollTo(id: index) } }
    }
}

// The website's numbers (points). Also used by "Where are you staying?" (StayStep.swift).
enum IntroLayout {
    static let side: CGFloat = 28           // the text's and the buttons' side margin
    static let artSide: CGFloat = 6         // the picture reaches almost to the screen's edges
    static let artTop: CGFloat = 28
    static let footBottom: CGFloat = 40     // under the buttons
    static let textBottom: CGFloat = 132    // under the text: the buttons and the gap above them
}

// The words on a picture screen: the bold headline, the muted line under it, a short note.
enum IntroLook {
    static let headline = TextLook(face: .sora, size: 32, weight: 700, scale: .largeTitle, tracking: -0.4)
    static let note = TextLook(face: .inter, size: 13, weight: 400, scale: .footnote, lineSpacing: 2)
    static let line = TextLook(face: .inter, size: 15, weight: 400, scale: .subheadline, color: BeaconColors.textMuted, lineSpacing: 4)
}

// One screen: the picture with its shapes, then the headline and the line under it.
private struct IntroPageView: View {
    var page: IntroPage
    var index: Int
    var scroll: Double
    var width: CGFloat
    var note: String    // one short line under the text, when there is something to say
    var shown: Bool
    var still: Bool     // Reduce Motion: the layers neither slide nor fade

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            art
                .frame(minHeight: 240, maxHeight: 470)
                .frame(maxHeight: .infinity, alignment: .bottom)
                .padding(.horizontal, IntroLayout.artSide).padding(.top, IntroLayout.artTop)
            VStack(alignment: .leading, spacing: 0) {
                Text(page.title).style(IntroLook.headline).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(page.text).style(IntroLook.line).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: 320, minHeight: 66, alignment: .topLeading).padding(.top, 14)
                Group {
                    if !note.isEmpty { Text(note).style(IntroLook.note).fixedSize(horizontal: false, vertical: true) }
                }
                .frame(maxWidth: 320, alignment: .leading).padding(.top, 8)
            }
            .padding(.horizontal, IntroLayout.side)
        }
        .padding(.bottom, IntroLayout.textBottom)
    }

    // VoiceOver reads the picture as one image; the shapes and layers are decoration.
    private var art: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                IntroShapes(color: page.tint.shapeColor, mirrored: index % 2 == 1, size: geo.size)
                ForEach(page.layers, id: \.self) { layer in
                    Image(decorative: page.imageName(layer)).resizable().aspectRatio(contentMode: .fit)
                        .frame(width: geo.size.width)
                        .padding(.bottom, geo.size.height * 0.08)
                        .offset(x: still ? 0 : IntroPages.slide(layer, page: index, scroll: scroll, width: width))
                        .opacity(shown ? 1 : 0)
                        .animation(still ? nil : .easeOut(duration: 0.45).delay(layer.fadeDelay), value: shown)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .bottom)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(page.description)
        .accessibilityAddTraits(.isImage)
    }
}

// Flat shapes floating behind the picture, one tint deeper than the screen: a triangle, a half ring, a circle,
// and three small dark dots. No gradients, no glow, no shadows. Every second screen has them mirrored.
struct IntroShapes: View {
    var color: Color
    var mirrored: Bool
    var size: CGSize

    var body: some View {
        let w = size.width, h = size.height
        ZStack(alignment: .topLeading) {
            // The triangle, pointing down.
            IntroTriangle().fill(color).frame(width: 64, height: 58)
                .rotationEffect(.degrees(mirrored ? -18 : 0))
                .offset(x: mirrored ? w - w * 0.13 - 64 : w - w * 0.14 - 64, y: h * (mirrored ? 0.20 : 0.08))
            // Half of a thick ring: its top half at the bottom right, or its bottom half at the top left.
            Circle().strokeBorder(color, lineWidth: 21).frame(width: 150, height: 150)
                .mask(alignment: mirrored ? .bottom : .top) { Rectangle().frame(height: 150 * (mirrored ? 0.52 : 0.48)) }
                .offset(x: mirrored ? -52 : w + 34 - 150, y: mirrored ? h * 0.02 : h - h * 0.06 - 150)
            Circle().fill(color.opacity(0.7)).frame(width: 96, height: 96)
                .offset(x: mirrored ? w + 30 - 96 : -34, y: h - h * 0.16 - 96)
            // On mirrored screens the dots sit apart from the half ring and the triangle, so nothing bunches in one corner.
            Circle().fill(BeaconColors.text).frame(width: 12, height: 12).offset(x: w * (mirrored ? 0.46 : 0.16), y: h * (mirrored ? 0.07 : 0.14))
            Circle().fill(BeaconColors.text).frame(width: 9, height: 9).offset(x: w - w * (mirrored ? 0.09 : 0.12) - 9, y: h * (mirrored ? 0.52 : 0.46))
            Circle().fill(BeaconColors.text).frame(width: 7, height: 7).offset(x: w * (mirrored ? 0.08 : 0.10), y: h * (mirrored ? 0.58 : 0.52))
        }
        .frame(width: w, height: h, alignment: .topLeading)
    }
}

private struct IntroTriangle: Shape {
    func path(in rect: CGRect) -> Path {
        Path { p in
            p.move(to: CGPoint(x: rect.midX, y: rect.maxY))
            p.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.12))
            p.closeSubpath()
        }
    }
}

// The arrow on the buttons: the website's line, drawn in a 24 pt box.
private struct IntroChevron: View {
    var back: Bool

    var body: some View {
        Path { p in
            p.move(to: CGPoint(x: back ? 15 : 9, y: 5))
            p.addLine(to: CGPoint(x: back ? 8 : 16, y: 12))
            p.addLine(to: CGPoint(x: back ? 15 : 9, y: 19))
        }
        .stroke(style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
    }
}

extension IntroTint {
    var color: Color {
        switch self {
        case .blue: BeaconColors.primaryTint
        case .amber: BeaconColors.amberTint
        case .green: BeaconColors.greenTint
        case .red: BeaconColors.redTint
        }
    }

    // One step deeper, for the flat shapes.
    var shapeColor: Color {
        switch self {
        case .blue: BeaconColors.primaryShape
        case .amber: BeaconColors.amberShape
        case .green: BeaconColors.greenShape
        case .red: BeaconColors.redShape
        }
    }
}

import SwiftUI

/// A scan becoming a card, at the head of the grid. The photo resolves under a
/// liquid surface while the read runs: broad shapes first, then form, and the
/// grain last, which is what makes it read as made rather than revealed.
///
/// The filter only exists while a scan is forming. At rest there is no tile.
struct FormingTile: View {
    let forming: FormingCard
    let width: CGFloat
    /// Drawn over a card that has just landed: it finishes, then gives way.
    var isHandoff = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var anchor: Anchor
    @State private var fade: Double = 1

    /// Where the progress was when the stage last changed, and where it is
    /// heading now. Everything on screen is read off this one number.
    private struct Anchor {
        var value: Double
        var date: Date
        var target: Double
        var approach: Double

        func progress(at date: Date) -> Double {
            let elapsed = max(0, date.timeIntervalSince(self.date))
            return target - (target - value) * exp(-elapsed / approach)
        }
    }

    init(forming: FormingCard, width: CGFloat, isHandoff: Bool = false) {
        self.forming = forming
        self.width = width
        self.isHandoff = isHandoff
        let start = isHandoff ? Motion.Forming.fillingTarget : 0
        let (target, approach) = Self.heading(for: forming.stage)
        _anchor = State(initialValue: Anchor(value: start, date: .now, target: target, approach: approach))
    }

    private static func heading(for stage: FormingCard.Stage) -> (target: Double, approach: Double) {
        switch stage {
        case .reading: (Motion.Forming.readingTarget, Motion.Forming.approach)
        case .filling: (Motion.Forming.fillingTarget, Motion.Forming.approach)
        case .landing: (1, Motion.Forming.finish)
        case .dissolving: (Motion.Forming.form.lowerBound, Motion.Forming.finish)
        }
    }

    private var height: CGFloat { width / CardTileLayout.aspectRatio }
    private var corner: CGFloat { width * 0.05 }

    var body: some View {
        Group {
            if reduceMotion {
                plate(progress: 1, time: 0)
                    .opacity(Motion.Forming.hazeOpacity * anchor.target + (1 - Motion.Forming.hazeOpacity))
                    .animation(.easeInOut(duration: Motion.Forming.dissolve), value: anchor.target)
            } else {
                TimelineView(.animation) { context in
                    plate(
                        progress: anchor.progress(at: context.date),
                        time: context.date.timeIntervalSinceReferenceDate
                    )
                }
            }
        }
        .frame(width: width, height: height)
        .modifier(Hover(isActive: !isHandoff, width: width))
        .opacity(fade)
        .allowsHitTesting(false)
        .accessibilityElement()
        .accessibilityLabel(Copy.readingScan)
        .onChange(of: forming.stage) { _, stage in
            let now = Date.now
            let (target, approach) = Self.heading(for: stage)
            anchor = Anchor(value: anchor.progress(at: now), date: now, target: target, approach: approach)
            if stage == .dissolving {
                withAnimation(.easeOut(duration: Motion.Forming.dissolve)) { fade = 0 }
            }
        }
        .task {
            guard isHandoff else { return }
            withAnimation(.easeInOut(duration: Motion.Forming.handoff).delay(Motion.Forming.finish * 2)) {
                fade = 0
            }
        }
    }

    @ViewBuilder
    private func plate(progress p: Double, time: Double) -> some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            shape.fill(Palette.hairline.opacity(0.4))
            if let image = forming.image {
                photo(image, progress: p, time: time)
            }
        }
        .frame(width: width, height: height)
        .clipShape(shape)
    }

    private func photo(_ image: CGImage, progress p: Double, time: Double) -> some View {
        let f = Motion.Forming.self
        let haze = f.smooth(f.haze, p)
        let form = f.smooth(f.form, p)
        let grain = f.smooth(f.grain, p)
        // Falls fast at first, then crawls through the small radii, which is
        // where the detail actually lives.
        let release = 1 - pow(1 - form, 2.2)
        let blur = width * f.mix((f.blur.shapes, f.blur.form), release) * (1 - grain)
        let ripple = reduceMotion ? 0 : f.rippleAmplitude * pow(1 - f.smooth(f.rippleStill, p), 1.5)

        return Image(decorative: image, scale: 1)
            .resizable()
            .interpolation(.high)
            .scaledToFill()
            .frame(width: width, height: height)
            .clipped()
            .modifier(Ripple(time: time, amplitude: ripple))
            .blur(radius: blur, opaque: true)
            .colorEffect(ShaderLibrary.kohiContrast(
                .float(f.mix((f.contrast.shapes, f.contrast.rest), form)),
                .float(f.paper)
            ))
            .saturation(f.mix((f.saturation.shapes, f.saturation.rest), form))
            .scaleEffect(f.mix((f.scale.shapes, f.scale.rest), f.smooth(0...0.9, p)))
            .opacity(haze * f.mix((f.hazeOpacity, 1), form))
    }
}

/// Above the paper, where the tile will land from, with the shadow of a card
/// that is nearly down.
private struct Hover: ViewModifier {
    let isActive: Bool
    let width: CGFloat

    func body(content: Content) -> some View {
        if isActive {
            let air = Motion.Forming.hover
            content
                .shadow(
                    color: Palette.cardShadow.opacity(Motion.Tile.settle(Motion.Tile.shadowOpacity, air)),
                    radius: width * Motion.Tile.settle(Motion.Tile.shadowRadius, air),
                    x: 0,
                    y: width * Motion.Tile.settle(Motion.Tile.shadowDrop, air)
                )
                .scaleEffect(1 + Motion.Tile.landScale * (1 - air))
                .offset(y: -Motion.Tile.landLift * (1 - air))
        } else {
            content
        }
    }
}

/// A slow drift on the surface, so it reads as water rather than a fixed
/// distortion. Nothing is displaced once the amplitude reaches zero.
private struct Ripple: ViewModifier {
    let time: Double
    let amplitude: CGFloat

    func body(content: Content) -> some View {
        content.distortionEffect(
            ShaderLibrary.kohiRipple(
                .float(time),
                .float(amplitude),
                .float(Motion.Forming.rippleWavelength)
            ),
            maxSampleOffset: CGSize(width: amplitude * 1.5, height: amplitude * 1.5),
            isEnabled: amplitude > 0.05
        )
    }
}

import SwiftUI

/// The card as a thing rather than a picture: it sits above the paper and catches
/// the light as you tilt the phone. Pinch zooms *inside* the silhouette — the
/// object never leaves its seat, and tilt / sheen stop while you inspect.
struct CardObject: View {
    let card: CoffeeCard
    let width: CGFloat
    /// Single tap turns the fiche over. Double-tap still zooms. Nil on every
    /// path that is not the fiche, so the scan's gestures stay as they were.
    var onFlip: (() -> Void)? = nil

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tilt = DeviceTilt()
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var inspect: CGImage?

    private var zoomed: Bool { scale > 1 }

    /// The tilt the card answers to: none while zoomed or with Reduce Motion.
    private var lean: (x: Double, y: Double) {
        zoomed || reduceMotion ? (0, 0) : (tilt.roll, tilt.pitch)
    }

    /// How much of the press applies. Nothing flat, all of it at full tilt.
    private var pressed: Double { min(1, hypot(lean.x, lean.y)) }

    var body: some View {
        lens
            .frame(width: width)
            // The lowered edge goes away: right edge for a positive roll, top
            // edge for a positive pitch.
            .rotation3DEffect(
                .degrees(-lean.x * Motion.Parallax.tilt),
                axis: (x: 0, y: 1, z: 0),
                perspective: Motion.Parallax.perspective
            )
            .rotation3DEffect(
                .degrees(lean.y * Motion.Parallax.tilt),
                axis: (x: 1, y: 0, z: 0),
                perspective: Motion.Parallax.perspective
            )
            .scaleEffect(1 - Motion.Parallax.sink * pressed)
            .shadow(
                color: .black.opacity(0.10),
                radius: width * 0.006,
                x: 0, y: width * 0.003
            )
            .shadow(
                color: Palette.cardShadow,
                radius: width * lerp(Motion.Object.shadowRadius, Motion.Parallax.pressedShadowRadius, pressed),
                x: -lean.x * Motion.Parallax.shadowCounterShift,
                y: width * lerp(Motion.Object.shadowDrop, Motion.Parallax.pressedShadowDrop, pressed)
                    + lean.y * Motion.Parallax.shadowCounterShift
            )
            .contentShape(Rectangle())
            .gesture(pinch)
            .highPriorityGesture(pan, including: zoomed ? .all : .none)
            .onTapGesture(count: 2, perform: toggle)
            .modifier(FlipTap(action: onFlip == nil ? nil : { if !zoomed { onFlip?() } }))
            .accessibilityHint("Pinch or double tap to zoom inside the card")
            .task { startTilt() }
            .onDisappear { tilt.stop() }
            .onChange(of: scenePhase) { _, phase in
                guard !zoomed else { return }
                phase == .active ? startTilt() : tilt.stop()
            }
            .onChange(of: card.id) { _, _ in resetLens() }
    }

    private var plate: some View {
        CardImageView(card: card, targetWidth: width)
    }

    /// Layout stays the resting plate. Zoom is a transform inside the mask.
    private var lens: some View {
        plate
            .opacity(0)
            .overlay {
                ZStack {
                    drawable
                        .scaleEffect(scale)
                        .offset(offset)
                    if !zoomed, !reduceMotion, tilt.isAvailable {
                        press
                    }
                }
            }
            .mask(plate)
    }

    @ViewBuilder
    private var drawable: some View {
        if let inspect, zoomed {
            Image(decorative: inspect, scale: 1)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
        } else {
            plate
        }
    }

    /// What makes the turn read as a press: the shadow pools where the card
    /// is deepest, under the low point, and the light catches the rim that
    /// has come up opposite it.
    private var press: some View {
        let low = UnitPoint(
            x: 0.5 + lean.x * Motion.Parallax.dentTravel,
            y: 0.5 - lean.y * Motion.Parallax.dentTravel
        )
        return ZStack {
            EllipticalGradient(
                colors: [Palette.ink.opacity(Motion.Parallax.dentOpacity * pressed), .clear],
                center: low,
                endRadiusFraction: Motion.Parallax.dentRadius
            )
            EllipticalGradient(
                colors: [.white.opacity(Motion.Parallax.rimOpacity * pressed), .clear],
                center: UnitPoint(x: 1 - low.x, y: 1 - low.y),
                endRadiusFraction: Motion.Parallax.rimRadius
            )
            .blendMode(.plusLighter)
        }
        .allowsHitTesting(false)
        .mask(plate)
    }

    private func lerp(_ a: CGFloat, _ b: CGFloat, _ t: Double) -> CGFloat {
        a + (b - a) * CGFloat(t)
    }

    private func startTilt() {
        guard !reduceMotion else { return }
        tilt.start()
    }

    private var pinch: some Gesture {
        MagnifyGesture()
            .onChanged { value in
                armInspect()
                scale = clamped(lastScale * value.magnification)
                offset = clampedOffset(lastOffset)
                freezeMotionIfNeeded()
            }
            .onEnded { _ in
                settle()
            }
    }

    private var pan: some Gesture {
        DragGesture()
            .onChanged { value in
                guard zoomed else { return }
                offset = clampedOffset(CGSize(
                    width: lastOffset.width + value.translation.width,
                    height: lastOffset.height + value.translation.height
                ))
            }
            .onEnded { _ in
                lastOffset = offset
            }
    }

    private func toggle() {
        armInspect()
        withAnimation(Motion.snappy) {
            if zoomed {
                scale = 1
                lastScale = 1
                offset = .zero
                lastOffset = .zero
            } else {
                scale = Motion.Object.zoomTap
                lastScale = Motion.Object.zoomTap
            }
        }
        freezeMotionIfNeeded()
    }

    private func settle() {
        let next = clamped(scale)
        withAnimation(Motion.snappy) {
            scale = next
            lastScale = next
            if next <= 1 {
                offset = .zero
                lastOffset = .zero
            } else {
                offset = clampedOffset(offset)
                lastOffset = offset
            }
        }
        freezeMotionIfNeeded()
    }

    private func resetLens() {
        scale = 1
        lastScale = 1
        offset = .zero
        lastOffset = .zero
        inspect = nil
        if scenePhase == .active { startTilt() }
    }

    private func freezeMotionIfNeeded() {
        if zoomed {
            tilt.stop()
        } else if scenePhase == .active {
            startTilt()
        }
    }

    private func armInspect() {
        guard inspect == nil else { return }
        let id = card.id
        let hasMask = card.hasMask
        Task {
            inspect = await Task.detached(priority: .userInitiated) {
                ImagePipeline.composed(id: id, hasMask: hasMask, maxPixel: 4096)
            }.value
        }
    }

    private func clamped(_ value: CGFloat) -> CGFloat {
        min(max(value, Motion.Object.zoomRange.lowerBound), Motion.Object.zoomRange.upperBound)
    }

    /// Keep the magnified image covering the silhouette — no empty paper inside the mask.
    private func clampedOffset(_ proposed: CGSize) -> CGSize {
        let height = plateHeight
        let maxX = max(0, width * (scale - 1) / 2)
        let maxY = max(0, height * (scale - 1) / 2)
        return CGSize(
            width: min(max(proposed.width, -maxX), maxX),
            height: min(max(proposed.height, -maxY), maxY)
        )
    }

    private var plateHeight: CGFloat {
        let ratio = card.aspectRatio > 0 ? card.aspectRatio : CardTileLayout.aspectRatio
        return width / CGFloat(ratio)
    }
}

/// Single tap, only when the fiche asked for a flip. Absent, the double-tap
/// zoom is the only tap on the scan.
private struct FlipTap: ViewModifier {
    var action: (() -> Void)?

    func body(content: Content) -> some View {
        if let action {
            content.onTapGesture(count: 1, perform: action)
        } else {
            content
        }
    }
}

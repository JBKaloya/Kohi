import SwiftUI

/// Every animation in Kohi comes from this file, and so does every number that
/// describes how something moves, tilts, lifts or casts a shadow. The point is
/// that the feel of the app can be retuned here without opening a single view.
///
/// Springs live at the top level. Everything else is grouped by the surface it
/// belongs to.
///
/// One number, several readings. A check is a fill, a tick and a strike read
/// off the same progress, not three transitions that have to agree. Overshoot
/// is allowed only where it cannot draw past an edge: the fill of a checkbox
/// may swell past full, the tick and the strike may not. Reduce Motion places
/// the value with no spring — views read `accessibilityReduceMotion` and pass
/// `nil` instead of one of these.
enum Motion {

    // MARK: - Springs

    /// Taps, press states, tag toggles. Critically damped, no overshoot.
    static let quick = Animation.spring(response: 0.22, dampingFraction: 1.0)

    /// Density changes, sheet content, coaching label swaps.
    static let snappy = Animation.spring(response: 0.35, dampingFraction: 0.82)

    /// Hero transition and other large surfaces.
    static let gentle = Animation.spring(response: 0.55, dampingFraction: 0.9)

    /// Deliberate overshoot. Reserved for a card landing in the grid.
    static let land = Animation.spring(response: 0.70, dampingFraction: 0.62)

    /// Tracks a finger. Used while a drag is in flight so it stays interruptible.
    static let tracking = Animation.interactiveSpring(response: 0.28, dampingFraction: 0.86)

    /// A digit column settling, and anything else that should land the way a
    /// rolling counter does. Bounce 60 from the brew-controls study:
    /// response 0.25, damping 0.36, a visible overshoot and no long ring.
    static let roll = Animation.spring(response: 0.25, dampingFraction: 0.36)

    /// How long the ones column moves before the tens, and each column after
    /// that. A carry should read as a carry rippling up the number.
    static let rollStagger: Double = 0.045

    /// A column further than this from its target jumps whole turns first,
    /// so a flick does not leave the ones column spinning for a second.
    static let rollJumpTurns: Double = 24

    /// The checkbox. The fill takes the raw spring, so it may pass 1.
    /// `tickLag` and `tickRun` are the strike's window on that same number:
    /// it starts a little late and finishes a little early.
    static let tick = roll
    static let tickLag: Double = 0.12
    static let tickRun: Double = 0.72

    /// A switch thumb. Stiffness 170, damping 21.5, mass 0.9 is a damping
    /// ratio near 0.87: a hint of give, and nothing that shows off.
    static let thumb = Animation.interpolatingSpring(mass: 0.9, stiffness: 170, damping: 21.5)

    /// How far a thumb lengthens along its travel. Dividing velocity by 600
    /// puts a normal crossing near 1.09; the cap leaves the top somewhere to go.
    enum Thumb {
        static let stretchDivisor: CGFloat = 600
        static let stretchCap: CGFloat = 0.4
        static let stretch: CGFloat = 0.36
    }

    /// A pill opening. The same spring as `roll`: width overshoots, then settles.
    static let open = roll

    /// A filter list unfolding from the corner of its pill. Damping 0.63:
    /// a small overshoot that reads as paper opening, then still.
    static let unfold = Animation.spring(response: 0.38, dampingFraction: 0.63)

    /// The unfold, in numbers: where the list starts, and the run of its rows.
    enum Unfold {
        static let scaleX: CGFloat = 0.86
        static let scaleY: CGFloat = 0.72
        static let lift: CGFloat = -10
        static let rowStagger: Double = 0.04
    }

    /// A value with mass. The handle is rigid; the fill is a softer spring
    /// behind it. Tuned so a fast drag throws the fill into the end stop.
    enum Slosh {
        /// 0 is a rigid fill, 100 is loose. 22 is a little give, not a wave.
        static let viscosity: Double = 22
        /// How far the handle coasts after release, 0…100.
        static let momentum: Double = 55
        /// How far the leading edge leans, 0…100.
        static let tilt: Double = 45
        /// What the end stop gives back. Without it the overshoot is swallowed.
        static let wallRestitution: Double = 0.42
    }

    /// Lifting the dial sheet to start a brew.
    enum Lift {
        /// Past this, letting go commits. Short of it, the sheet drops back.
        static let threshold: CGFloat = 120
        /// How much of the travel past the threshold still follows the finger.
        static let rubber: CGFloat = 0.35
        /// The sheet leaving upward, revealing the timer.
        static let commit = gentle
        /// The sheet falling back onto the dial.
        static let giveUp = land
    }

    /// Staggered delay for a run of elements, capped so long lists never crawl.
    static func stagger(_ index: Int, step: Double = 0.035, cap: Double = 0.28) -> Double {
        min(Double(index) * step, cap)
    }

    // MARK: - Grid tile

    /// A card lying on the paper in the grid, and the way a new one arrives.
    ///
    /// The landing values are all expressed as "where the card starts", and are
    /// interpolated to rest by a single 0-to-1 `landing` progress.
    enum Tile {
        /// Scale while a tile is held down.
        static let pressScale: CGFloat = 0.965

        /// How much bigger the card is at the top of its descent.
        static let landScale: CGFloat = 0.22
        /// How far above its resting place the card starts, in points.
        static let landLift: CGFloat = 34
        /// Opacity at the top of the descent.
        static let landOpacity: Double = 0.2

        /// Shadow opacity, as a fraction of `Palette.cardShadow`, in the air and at rest.
        static let shadowOpacity = (air: 0.55, rest: 1.0)
        /// Shadow radius as a fraction of tile width, in the air and at rest.
        static let shadowRadius = (air: 0.16, rest: 0.045)
        /// Shadow drop as a fraction of tile width, in the air and at rest.
        static let shadowDrop = (air: 0.10, rest: 0.022)

        /// The spring overshoots for a while after contact, so the haptic is
        /// fired on this delay rather than at the end of the animation.
        static let touchdown = Duration.milliseconds(190)
        /// How long a tile stays marked as newly landed.
        static let landingWindow = Duration.milliseconds(1100)

        /// Interpolates an air value to a rest value over the landing progress.
        static func settle(_ pair: (air: Double, rest: Double), _ landing: Double) -> Double {
            pair.air + (pair.rest - pair.air) * landing
        }
    }

    // MARK: - A scan forming into a card

    /// The photo at the head of the grid while the scan is read. Broad shapes
    /// first, then form, then grain: the large decisions before the fine ones.
    ///
    /// The run is not on a clock. Each stage of the read has a target, and the
    /// progress closes on it without ever arriving, so a slow read slows the
    /// picture down instead of stalling it at a fake 99.
    enum Forming {
        /// Where the progress heads while the text is read.
        static let readingTarget: Double = 0.35
        /// Where it heads while the barcode, the link and the model run, and
        /// where it waits while the edit sheet is open.
        static let fillingTarget: Double = 0.8
        /// Seconds to cover about two thirds of the way to the next target.
        static let approach: Double = 1.4
        /// The same, for the last stretch played with the landing.
        static let finish: Double = 0.14
        /// How long the photo takes to give way to the card once it has landed.
        static let handoff: Double = 0.55
        /// How long a scan that will not become a card takes to go.
        static let dissolve: Double = 0.42

        /// The three windows on the progress, each a smoothstep.
        static let haze: ClosedRange<Double> = 0...0.3
        static let form: ClosedRange<Double> = 0.1...0.82
        static let grain: ClosedRange<Double> = 0.7...1

        /// Blur as a fraction of tile width: heavy enough to leave masses, and
        /// the small residue that only the grain window clears.
        static let blur = (shapes: 0.12, form: 0.01)
        /// Contrast pushed hard while it is shapes, so they read as shapes and
        /// not fog. It turns about the paper's luminance, so the card stock
        /// holds and the ink deepens.
        static let contrast = (shapes: 2.4, rest: 1.0)
        static let paper: Double = 0.9
        static let saturation = (shapes: 0.55, rest: 1.0)
        static let scale = (shapes: 1.04, rest: 1.0)
        /// Opacity of the photo over the paper, at the start of the form window.
        static let hazeOpacity: Double = 0.7
        /// Largest displacement of the liquid surface, in points, and the size
        /// of its waves. It stills as the picture forms.
        static let rippleAmplitude: CGFloat = 5
        static let rippleWavelength: CGFloat = 38
        static let rippleStill: ClosedRange<Double> = 0.05...0.9

        /// The tile hovers while it forms, a little above where it will land:
        /// this far along the tile's landing progress. A card that formed
        /// lands from here rather than from the top of the drop.
        static let hover: Double = 0.78

        /// Longest edge of the photo the tile forms from.
        static let previewPixels = 720

        static func smooth(_ window: ClosedRange<Double>, _ value: Double) -> Double {
            let span = window.upperBound - window.lowerBound
            let u = min(max((value - window.lowerBound) / span, 0), 1)
            return u * u * (3 - 2 * u)
        }

        static func mix(_ pair: (Double, Double), _ t: Double) -> Double {
            pair.0 + (pair.1 - pair.0) * t
        }
    }

    // MARK: - The card as an object in the detail view

    enum Object {
        /// Card width as a fraction of the screen.
        static let widthFraction: CGFloat = 0.68
        /// Resting shadow radius and drop, as fractions of card width.
        static let shadowRadius: CGFloat = 0.06
        static let shadowDrop: CGFloat = 0.03
        /// Pinch range on the object itself. 1 is the object at rest.
        static let zoomRange: ClosedRange<CGFloat> = 1...5
        /// Double-tap zooms *into* the plate, still clipped to the silhouette.
        static let zoomTap: CGFloat = 2.5
    }

    // MARK: - Tilting the card with the phone

    /// The card gives under the tilt instead of rising to meet it. The edge you
    /// lower goes away from you, as if a marble had rolled there and pressed
    /// it in: the shadow pools where it is deepest and the light catches the
    /// rim opposite. A card that rises to the phone is being displayed; one
    /// that gives under it is being handled.
    enum Parallax {
        /// Device motion samples per second.
        static let updateInterval: TimeInterval = 1.0 / 60.0
        /// Tilt in radians that maps to the full effect. Beyond this it clamps,
        /// so the card never slides off its own shadow.
        static let range: Double = 0.5
        /// The spring on the tilt, per sixtieth of a second. Damping ratio
        /// -ln(decay) / (2 √stiffness) ≈ 0.41: weight, a small overshoot, and
        /// no ring that outlasts the gesture.
        static let stiffness: Double = 0.16
        static let decay: Double = 0.72
        /// Seconds for the resting pose to follow a new way of holding the
        /// phone, so the card settles flat again instead of staying pressed.
        static let recenter: Double = 3.5

        /// Degrees of 3D rotation at full tilt.
        static let tilt: Double = 9
        /// Perspective for that rotation. Smaller is a longer lens.
        static let perspective: CGFloat = 0.5
        /// How far the card retreats at full tilt, as a fraction of its size.
        /// Past a few per cent it stops being a press and becomes a zoom.
        static let sink: CGFloat = 0.03

        /// A pressed card has less air under it, so its shadow draws in.
        /// Radius and drop as fractions of card width.
        static let pressedShadowRadius: CGFloat = 0.032
        static let pressedShadowDrop: CGFloat = 0.014
        /// How far the shadow slides against the tilt, in points.
        static let shadowCounterShift: CGFloat = 5

        /// The dent under the low point and the rim light opposite it, as
        /// radii in fractions of the card and peak opacities.
        static let dentRadius: CGFloat = 0.42
        static let dentOpacity: Double = 0.3
        static let rimRadius: CGFloat = 0.52
        static let rimOpacity: Double = 0.2
        /// How far from the centre the low point travels at full tilt.
        static let dentTravel: CGFloat = 0.5
    }

    // MARK: - Taste radar

    enum Radar {
        /// Radius as a fraction of the sheet's content width.
        static let radiusFraction: CGFloat = 0.38
        /// Labels sit this far outside the outer ring.
        static let labelOffset: CGFloat = 14
        static let stroke: CGFloat = 1
        static let fillOpacity: Double = 0.08
        static let vertex: CGFloat = 4
        static let rings: [Int] = [2, 4, 6, 8, 10]
    }

    // MARK: - The grid itself

    enum Grid {
        /// Pinch magnification is damped before it scales the grid, so a fast
        /// gesture does not throw the layout off screen before it snaps.
        static let pinchDamping: CGFloat = 0.55
        static let pinchClamp: ClosedRange<CGFloat> = 0.72...1.5
        static let minimumScaleDelta: CGFloat = 0.08
        /// How many cards to render at the next density before a pinch lands.
        static let prewarmCount = 40
        /// The first page at the launch density, warmed before the first scroll.
        static let launchPrewarmCount = 12
    }

    // MARK: - Scan overlay

    /// The outline tightens as the lock completes, so each of these is a pair
    /// of "searching" and "locked" values.
    enum Overlay {
        static let fillOpacity = (open: 0.06, locked: 0.16)
        static let strokeOpacity = (open: 0.55, locked: 1.0)
        static let strokeWidth = (open: 1.5, locked: 3.0)
        static let tickLength = (open: 16.0, locked: 28.0)
        static let tickWidth = (open: 2.5, locked: 4.0)

        static func settle(_ pair: (open: Double, locked: Double), _ progress: Double) -> Double {
            pair.open + (pair.locked - pair.open) * progress
        }
    }

    // MARK: - Fields

    /// Focus, hint, residue and keyboard clearance for catalogue rows.
    /// Views must not invent local springs or paddings for fields.
    enum Field {
        /// Hairline opacity for an empty optional row at rest.
        static let optionalRuleOpacity: Double = 0.55
        /// Rise of the hint line when focus arrives.
        static let hintRise: CGFloat = 4
        /// iOS already lifts the scroll view for the keyboard. Extra padding
        /// here stacked a band of paper above it.
        static let keyboardClearance: CGFloat = 0
        /// `paperShade` inset around a focused value, matching `GuessHighlight`.
        static let focusShadePad = (h: CGFloat(6), v: CGFloat(3))
        static let focusShadeRadius: CGFloat = 5
        /// How long a struck derived value stays visible after it is overwritten.
        static let residueHold = Duration.milliseconds(320)
    }

    // MARK: - Chrome

    enum Chrome {
        /// Scale while the floating scan button is held.
        static let buttonPressScale: CGFloat = 0.92
        /// Scale while the shutter is held.
        static let shutterPressScale: CGFloat = 0.88
        /// The empty state fades up slightly late, so it does not race the grid.
        static let emptyStateRise: CGFloat = 14
        static let emptyStateDelay: Double = 0.12
        /// A key in a rolling counter, pressed. 0.9, back on `quick`.
        static let keyPressScale: CGFloat = 0.9
    }
}

/// Press-scale button style driven by `configuration.isPressed`, so the
/// press visual never steals the tap from the `Button`'s action.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = Motion.Chrome.buttonPressScale

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(Motion.quick, value: configuration.isPressed)
    }
}

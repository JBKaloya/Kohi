import SwiftUI

/// Where the coffee came from, on a turning globe.
///
/// Orthographic, seen from a little above the equator, so the coffee belt —
/// the band between the tropics where every coffee on the shelf was grown —
/// falls across the middle of the disc rather than along its rim. No coastline:
/// the graticule is the drawing, the belt is the only region that matters, and
/// a pin that has nothing under it is still unambiguous once the parallels
/// around it are legible.
///
/// It drifts on its own, takes a drag, and turns to face an origin when the
/// stamp row asks it to. Everything is computed from the frame's date rather
/// than accumulated into state, so a pause and a resume cannot drift apart.
struct CoffeeGlobe: View {
    struct Pin: Equatable, Sendable {
        let iso: String
        let bags: Int
    }

    let pins: [Pin]

    /// The origin the card is currently naming. The globe turns to bring it
    /// under the viewer and holds there before resuming its drift.
    var focus: String?

    /// Degrees of longitude per second, unattended.
    static let driftRate: Double = 7

    /// The viewer's latitude. Low enough that the belt stays wide, high enough
    /// that the parallels read as a sphere and not as a target.
    static let viewerLatitude: Double = 16

    /// Opens on the Rift valley, and does not start drifting until the card is
    /// actually on screen. The clock has to be set on that first appearance:
    /// measured from `distantPast` the drift would already be some 10¹⁰ degrees
    /// along, which is both an arbitrary opening pose and far past the range
    /// where a double still has degrees of precision to give the sines.
    @State private var spin = Spin(from: 38, to: 38, start: .distantPast, duration: 0, resume: .distantFuture)
    @State private var dragBase: Double?
    @State private var isOnScreen = false

    @Environment(\.surface) private var surface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TimelineView(.animation(paused: !isOnScreen || scenePhase != .active)) { context in
            Canvas { canvas, size in
                draw(canvas: &canvas, size: size, longitude: spin.longitude(at: context.date, drifting: !reduceMotion))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .contentShape(Circle())
        .gesture(turn)
        .onAppear {
            isOnScreen = true
            if spin.resume == .distantFuture, dragBase == nil { spin.resume = .now }
        }
        .onDisappear { isOnScreen = false }
        .onChange(of: focus, initial: true) { _, iso in
            guard let iso, let place = OriginAtlas.place(iso) else { return }
            face(place.longitude)
        }
        .accessibilityHidden(true)
    }

    private var turn: some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { value in
                let base = dragBase ?? spin.longitude(at: .now, drifting: !reduceMotion)
                if dragBase == nil { dragBase = base }
                // A drag across the whole disc turns the globe half a hemisphere;
                // more than that and a thumb flick loses the belt entirely.
                spin = Spin(
                    from: base - value.translation.width * 0.45,
                    to: base - value.translation.width * 0.45,
                    start: .distantPast,
                    duration: 0,
                    resume: .distantFuture
                )
            }
            .onEnded { _ in
                dragBase = nil
                spin = Spin(
                    from: spin.to, to: spin.to, start: .distantPast, duration: 0,
                    resume: .now.addingTimeInterval(1.5)
                )
            }
    }

    /// Turns the shortest way round to put `longitude` under the viewer.
    private func face(_ longitude: Double) {
        let current = spin.longitude(at: .now, drifting: !reduceMotion)
        var delta = (longitude - current).truncatingRemainder(dividingBy: 360)
        if delta > 180 { delta -= 360 }
        if delta < -180 { delta += 360 }
        let duration = reduceMotion ? 0 : 0.55
        spin = Spin(
            from: current,
            to: current + delta,
            start: .now,
            duration: duration,
            resume: .now.addingTimeInterval(duration + 2)
        )
    }

    // MARK: - Drawing

    private func draw(canvas: inout GraphicsContext, size: CGSize, longitude: Double) {
        let radius = min(size.width, size.height) / 2 - 7
        guard radius > 8 else { return }
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let ink = surface.ink

        canvas.fill(Path(ellipseIn: disc(centre, radius)), with: .color(surface.well))
        canvas.stroke(Path(ellipseIn: disc(centre, radius)), with: .color(ink.opacity(0.22)), lineWidth: 1)

        compass(&canvas, centre: centre, radius: radius, ink: ink)

        for lat in stride(from: -80.0, through: 80.0, by: 10) {
            let belt = abs(lat) <= 23.5
            canvas.stroke(
                parallel(lat, centre: centre, radius: radius, longitude: longitude),
                with: .color(ink.opacity(belt ? 0.46 : 0.15)),
                lineWidth: 1
            )
        }

        for lon in stride(from: 0.0, to: 360.0, by: 20) {
            canvas.stroke(
                meridian(lon, centre: centre, radius: radius, longitude: longitude),
                with: .color(ink.opacity(0.13)),
                lineWidth: 1
            )
        }

        // The two edges of the belt, named rather than merely darker.
        for tropic in [23.5, -23.5] {
            canvas.stroke(
                parallel(tropic, centre: centre, radius: radius, longitude: longitude),
                with: .color(ink.opacity(0.5)),
                style: StrokeStyle(lineWidth: 1.4, dash: [3, 3])
            )
        }

        for pin in pins {
            guard let place = OriginAtlas.place(pin.iso) else { continue }
            let p = project(
                latitude: place.latitude, longitude: place.longitude,
                centre: centre, radius: radius, viewerLongitude: longitude
            )
            guard p.isVisible else { continue }
            // East Africa is genuinely crowded — Ethiopia, Kenya, Rwanda and
            // Burundi sit within fifteen degrees of each other — so the pins
            // have to stay small enough to read as four and not as one blot.
            let r = 1.5 + min(2.1, Double(pin.bags) * 0.2)
            let dot = CGRect(x: p.point.x - r, y: p.point.y - r, width: r * 2, height: r * 2)
            canvas.fill(Path(ellipseIn: dot), with: .color(ink.opacity(0.22 + p.depth * 0.52)))
            if pin.iso == focus {
                canvas.stroke(
                    Path(ellipseIn: dot.insetBy(dx: -4, dy: -4)),
                    with: .color(ink.opacity(0.55)),
                    lineWidth: 1
                )
            }
        }
    }

    private func disc(_ centre: CGPoint, _ radius: CGFloat) -> CGRect {
        CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)
    }

    /// The ring of ticks outside the limb. Five degrees apart, longer every
    /// thirty, which is what gives the drift something to be read against.
    private func compass(_ canvas: inout GraphicsContext, centre: CGPoint, radius: CGFloat, ink: Color) {
        var ticks = Path()
        for degrees in stride(from: 0.0, to: 360.0, by: 5) {
            let long = degrees.truncatingRemainder(dividingBy: 30) == 0
            let a = degrees * .pi / 180
            let inner = radius + 2
            let outer = radius + (long ? 6 : 3.5)
            ticks.move(to: CGPoint(x: centre.x + cos(a) * inner, y: centre.y + sin(a) * inner))
            ticks.addLine(to: CGPoint(x: centre.x + cos(a) * outer, y: centre.y + sin(a) * outer))
        }
        canvas.stroke(ticks, with: .color(ink.opacity(0.2)), lineWidth: 1)
    }

    private func parallel(
        _ latitude: Double, centre: CGPoint, radius: CGFloat, longitude: Double
    ) -> Path {
        var path = Path()
        var started = false
        for step in stride(from: -180.0, through: 180.0, by: 4) {
            let p = project(
                latitude: latitude, longitude: longitude + step,
                centre: centre, radius: radius, viewerLongitude: longitude
            )
            guard p.isVisible else { started = false; continue }
            if started { path.addLine(to: p.point) } else { path.move(to: p.point); started = true }
        }
        return path
    }

    private func meridian(
        _ meridian: Double, centre: CGPoint, radius: CGFloat, longitude: Double
    ) -> Path {
        var path = Path()
        var started = false
        for latitude in stride(from: -88.0, through: 88.0, by: 4) {
            let p = project(
                latitude: latitude, longitude: meridian,
                centre: centre, radius: radius, viewerLongitude: longitude
            )
            guard p.isVisible else { started = false; continue }
            if started { path.addLine(to: p.point) } else { path.move(to: p.point); started = true }
        }
        return path
    }

    /// Orthographic projection: the globe as seen from far enough away that the
    /// rays are parallel. `depth` is how square-on the point faces the viewer,
    /// which is what fades a pin as it turns towards the limb.
    func project(
        latitude: Double, longitude: Double,
        centre: CGPoint, radius: CGFloat, viewerLongitude: Double
    ) -> (point: CGPoint, depth: Double, isVisible: Bool) {
        let lat = latitude * .pi / 180
        let delta = (longitude - viewerLongitude) * .pi / 180
        let viewer = Self.viewerLatitude * .pi / 180

        let x = cos(lat) * sin(delta)
        let y = cos(viewer) * sin(lat) - sin(viewer) * cos(lat) * cos(delta)
        let z = sin(viewer) * sin(lat) + cos(viewer) * cos(lat) * cos(delta)

        return (
            // Screen y grows downward; the projection's does not.
            point: CGPoint(x: centre.x + radius * x, y: centre.y - radius * y),
            depth: max(0, z),
            isVisible: z >= 0
        )
    }

    /// Where the globe is pointing at a given instant, as one expression.
    ///
    /// A glide, then a hold, then the drift again. Nothing is accumulated, so
    /// pausing the timeline off-screen cannot leave the globe out of step.
    struct Spin: Equatable, Sendable {
        var from: Double
        var to: Double
        var start: Date
        var duration: Double
        var resume: Date

        func longitude(at date: Date, drifting: Bool) -> Double {
            let gliding = date.timeIntervalSince(start)
            if duration > 0, gliding < duration {
                let t = max(0, gliding / duration)
                // Ease out, settling rather than arriving.
                return from + (to - from) * (1 - pow(1 - t, 3))
            }
            guard drifting else { return to }
            let drifted = date.timeIntervalSince(resume)
            return to + max(0, drifted) * CoffeeGlobe.driftRate
        }
    }
}

/// Where each origin sits, to the nearest growing region rather than the
/// nearest capital: Yunnan for China, Sumatra for Indonesia, Kona for the
/// United States. A pin on Beijing would be a pin in the wrong hemisphere of
/// the belt.
nonisolated enum OriginAtlas {
    struct Place: Equatable, Sendable {
        let latitude: Double
        let longitude: Double
    }

    static func place(_ iso: String) -> Place? { places[iso.lowercased()] }

    static let places: [String: Place] = [
        "bi": Place(latitude: -3.4, longitude: 29.9),
        "bo": Place(latitude: -16.3, longitude: -64.0),
        "br": Place(latitude: -21.2, longitude: -45.0),
        "cm": Place(latitude: 5.5, longitude: 10.4),
        "cn": Place(latitude: 25.0, longitude: 100.5),
        "co": Place(latitude: 4.6, longitude: -74.1),
        "cr": Place(latitude: 9.7, longitude: -84.0),
        "cu": Place(latitude: 21.9, longitude: -79.5),
        "do": Place(latitude: 18.7, longitude: -70.2),
        "ec": Place(latitude: -1.0, longitude: -78.5),
        "et": Place(latitude: 6.2, longitude: 38.2),
        "gt": Place(latitude: 14.6, longitude: -90.5),
        "hn": Place(latitude: 14.8, longitude: -87.0),
        "ht": Place(latitude: 19.0, longitude: -72.3),
        "id": Place(latitude: 2.0, longitude: 99.0),
        "in": Place(latitude: 12.5, longitude: 75.8),
        "jm": Place(latitude: 18.1, longitude: -77.3),
        "ke": Place(latitude: -0.5, longitude: 37.3),
        "la": Place(latitude: 15.1, longitude: 106.0),
        "lk": Place(latitude: 7.3, longitude: 80.6),
        "mg": Place(latitude: -18.8, longitude: 47.0),
        "mm": Place(latitude: 21.0, longitude: 96.1),
        "mw": Place(latitude: -13.3, longitude: 34.3),
        "mx": Place(latitude: 16.8, longitude: -96.7),
        "ni": Place(latitude: 13.0, longitude: -86.0),
        "np": Place(latitude: 28.0, longitude: 84.1),
        "pa": Place(latitude: 8.5, longitude: -82.4),
        "pe": Place(latitude: -6.5, longitude: -78.0),
        "pg": Place(latitude: -6.1, longitude: 145.4),
        "ph": Place(latitude: 14.6, longitude: 121.0),
        "rw": Place(latitude: -1.9, longitude: 29.9),
        "sv": Place(latitude: 13.8, longitude: -89.2),
        "th": Place(latitude: 19.9, longitude: 99.8),
        "tw": Place(latitude: 23.7, longitude: 120.9),
        "tz": Place(latitude: -3.4, longitude: 36.7),
        "ug": Place(latitude: 0.8, longitude: 32.6),
        "us": Place(latitude: 19.6, longitude: -155.5),
        "ve": Place(latitude: 8.6, longitude: -70.2),
        "vn": Place(latitude: 12.7, longitude: 108.1),
        "ye": Place(latitude: 15.3, longitude: 44.2),
        "zm": Place(latitude: -13.1, longitude: 28.6),
        "zw": Place(latitude: -18.5, longitude: 32.6),
    ]
}

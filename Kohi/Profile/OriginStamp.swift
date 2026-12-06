import SwiftUI

/// A country, stamped.
///
/// `OriginStickers.xcassets` already holds 42 of these as full-colour travel
/// vignettes with grain, and they are right on the back of a card. Eleven of
/// them on a settings page is a different matter: the passport asks for their
/// other state — one line, one ink, the country written inside. Same
/// catalogue, same ISO key, different render.
struct OriginStamp: View {
    let iso: String
    let name: String
    let bags: Int

    /// Full ink for the origin the globe is showing, faded otherwise.
    var isActive = false

    /// Where this origin sits among the most drunk, 0…1. Drives how firmly the
    /// stamp was pressed, so the row reads as a frequency without a legend.
    var weight: Double = 1

    var size: CGFloat = 58

    @Environment(\.surface) private var surface

    var body: some View {
        VStack(spacing: 4) {
            impression
            // The country reads under the stamp, not in it. A full name set
            // inside a 58-point silhouette lands around six points on glass,
            // and the long ones break the narrower outlines besides.
            Text(name)
                .font(Typography.tag)
                .foregroundStyle(surface.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
                .frame(width: size + 14)
        }
        .opacity(isActive ? 1 : 0.34 + weight * 0.42)
        .animation(Motion.snappy, value: isActive)
        .accessibilityElement()
        .accessibilityLabel("\(name), \(bags == 1 ? "1 bag" : "\(bags) bags")")
    }

    /// The impression itself: the double filet, the code, the count. Drawn in a
    /// 100-point box and scaled, so every silhouette keeps its proportions
    /// whatever size the row is given.
    private var impression: some View {
        let outline = Outline.of(iso)
        return ZStack {
            outline.path(in: Self.box).stroke(surface.ink, style: .init(lineWidth: 3, lineJoin: .round))
            outline.inner(in: Self.box).stroke(surface.ink, style: .init(lineWidth: 1.2, lineJoin: .round))
            VStack(spacing: 0) {
                Text(iso.uppercased())
                    .font(.system(size: 27, weight: .semibold, design: .monospaced))
                Text("×\(bags)")
                    .font(.system(size: 14, weight: .regular, design: .monospaced))
                    .opacity(0.75)
            }
            .foregroundStyle(surface.ink)
        }
        .frame(width: 100, height: 100)
        .scaleEffect(size / 100)
        .frame(width: size, height: size)
        .rotationEffect(.degrees(Self.tilt(iso)))
    }

    private static let box = CGRect(x: 0, y: 0, width: 100, height: 100)

    /// A few degrees off square, because a stamp is pressed by hand. Derived
    /// from the code so a country always leans the same way.
    static func tilt(_ iso: String) -> Double {
        let angles: [Double] = [-6, 4, -3, 7, -5, 2, -8]
        return angles[seed(iso) % angles.count]
    }

    /// `hashValue` is salted per launch in Swift, so a stamp built on it would
    /// change silhouette every time the app starts. The scalars do not move.
    static func seed(_ iso: String) -> Int {
        iso.lowercased().unicodeScalars.reduce(0) { $0 &+ Int($1.value) }
    }

    enum Outline: CaseIterable {
        case shield, octagon, circle, banner, lozenge

        static func of(_ iso: String) -> Outline {
            allCases[OriginStamp.seed(iso) % allCases.count]
        }

        func path(in rect: CGRect) -> Path {
            let s = { (x: CGFloat, y: CGFloat) in
                CGPoint(x: rect.minX + x / 100 * rect.width, y: rect.minY + y / 100 * rect.height)
            }
            var path = Path()
            switch self {
            case .shield:
                path.move(to: s(8, 10))
                path.addLine(to: s(92, 10))
                path.addLine(to: s(92, 56))
                path.addCurve(to: s(50, 94), control1: s(92, 74), control2: s(72, 86))
                path.addCurve(to: s(8, 56), control1: s(28, 86), control2: s(8, 74))
                path.closeSubpath()
            case .octagon:
                path.addLines([s(32, 6), s(68, 6), s(94, 32), s(94, 68), s(68, 94), s(32, 94), s(6, 68), s(6, 32)])
                path.closeSubpath()
            case .circle:
                path.addEllipse(in: rect.insetBy(dx: rect.width * 0.06, dy: rect.height * 0.06))
            case .banner:
                // Tall enough that the code and its count clear both filets.
                path.addLines([s(4, 16), s(96, 16), s(84, 50), s(96, 84), s(4, 84), s(16, 50)])
                path.closeSubpath()
            case .lozenge:
                path.addLines([s(50, 4), s(96, 50), s(50, 96), s(4, 50)])
                path.closeSubpath()
            }
            return path
        }

        /// The second rule a passport stamp always has inside the first.
        func inner(in rect: CGRect) -> Path {
            let inset = self == .circle ? 0.14 : 0.1
            return path(in: rect.insetBy(dx: rect.width * inset, dy: rect.height * inset))
        }
    }
}

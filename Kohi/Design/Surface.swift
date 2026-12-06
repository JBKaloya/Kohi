import SwiftUI

/// A ground to draw on, with every role the catalogue needs already resolved
/// for it.
///
/// Kohi has two grounds and has never named either. `design-system.md` §7
/// describes them in prose — *Archive (papier)* and *Scan (obscur)* — but only
/// the first was ever written down: the scan flow runs on `Palette.scanBackdrop`
/// and then paints itself with pure white at whatever opacity each view felt
/// like. Naming the ground lets one row, one label or one rule be laid on
/// either without knowing which.
///
/// This is not a theme engine and it is not dark mode. Two grounds, six roles,
/// no third. `Palette.primary` and `Palette.secondary` stay out of it: they
/// identify brew A and brew B and say nothing about a ground.
struct Surface: Equatable, Sendable {
    /// The ground itself.
    let field: Color

    /// A sheet laid on the ground: a card, the passport.
    let raised: Color

    /// A recess cut into it: a fold, a `RollingCounter`, a `RollingPicker`.
    let well: Color

    /// Text that carries.
    let ink: Color

    /// Catalogue labels and captions.
    let inkMuted: Color

    /// Every rule in the app, at 1 pt.
    let hairline: Color

    /// True when the ground is dark. Read only by chrome that has to branch:
    /// the status bar, a `ProgressView` tint, a shadow that would not show.
    let isDark: Bool

    /// Today's archive, unchanged. Every value is the one `Palette` already has,
    /// which is what lets this token arrive without moving a pixel.
    static let paper = Surface(
        field: Palette.paper,
        raised: Palette.paperShade,
        well: Palette.well,
        ink: Palette.ink,
        inkMuted: Palette.inkMuted,
        hairline: Palette.hairline,
        isDark: false
    )

    /// The ground the camera already runs on, written down at last. The text is
    /// warm paper, never pure white — the archive has no pure white in it, and
    /// a dark screen that borrows the paper's warmth still belongs to the app.
    static let ink = Surface(
        field: Palette.scanBackdrop,
        raised: Color(red: 0.110, green: 0.102, blue: 0.090),
        well: Palette.paper.opacity(0.06),
        ink: Palette.paper,
        inkMuted: Palette.paper.opacity(0.52),
        hairline: Palette.paper.opacity(0.14),
        isDark: true
    )
}

extension Surface {
    /// What gets persisted. A `Color` is not `Codable`, and a ground is never
    /// stored anyway — only the name of the one that was chosen.
    enum Name: String, Codable, CaseIterable, Identifiable, Sendable {
        case paper
        case ink

        var id: String { rawValue }

        var surface: Surface {
            switch self {
            case .paper: .paper
            case .ink: .ink
            }
        }

        var label: String {
            switch self {
            case .paper: "Paper"
            case .ink: "Ink"
            }
        }
    }
}

extension EnvironmentValues {
    /// Defaults to `.paper`, so every screen written before this token keeps
    /// its colours with no edit.
    @Entry var surface: Surface = .paper
}

extension View {
    /// Lays this view on a ground: everything below reads it, and the ground is
    /// painted behind. For a region inside a screen — a card, a block.
    func surface(_ surface: Surface) -> some View {
        environment(\.surface, surface)
            .background(surface.field)
    }

    /// A sheet laid on the ground rather than the ground itself, painted in
    /// `raised`. Use this for a card: on a paper card sitting on the paper
    /// page, `field` would be the page's own colour and the card would have no
    /// edge at all.
    func surfaceCard(_ surface: Surface) -> some View {
        environment(\.surface, surface)
            .background(surface.raised)
    }

    /// The same for a whole screen: the ground runs under the safe area and the
    /// system chrome follows it.
    ///
    /// `KohiApp` still pins the scene to `.preferredColorScheme(.light)`, so the
    /// status bar will not follow until the scan flow adopts this token and that
    /// pin comes off with it.
    func surfaceScreen(_ surface: Surface) -> some View {
        environment(\.surface, surface)
            .background(surface.field.ignoresSafeArea())
            .colorScheme(surface.isDark ? .dark : .light)
    }
}

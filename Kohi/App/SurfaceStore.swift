import Foundation
import Observation

/// Which ground the passport is drawn on. Both ship, so the choice can be made
/// with the thing in hand rather than from a mockup; the switch lives in the
/// test bench at the bottom of the settings sheet, which is what a bench is for.
///
/// Stored in UserDefaults, like `CardLookStore`. It is a way of looking at the
/// archive, not a fact about it.
@MainActor
@Observable
final class SurfaceStore {
    static let passportKey = "display.passportSurface"

    private let defaults: UserDefaults

    /// Ink is what a fresh install sees.
    var passport: Surface.Name {
        didSet { defaults.set(passport.rawValue, forKey: Self.passportKey) }
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        passport = Surface.Name(rawValue: defaults.string(forKey: Self.passportKey) ?? "") ?? .ink
    }
}

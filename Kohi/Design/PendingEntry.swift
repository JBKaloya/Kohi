import SwiftUI

/// The number being typed in a sheet, until it is kept.
///
/// A counter writes its value when its keyboard closes, not at every key: on
/// the way to 14 g, "1" would carry the water to 1 g. Save can be tapped with
/// the keyboard still up, so it asks here first. Without it the sheet saved
/// what was there before and the typed number was lost.
@MainActor
final class PendingEntry {
    /// For the screens that do not hold their own: one keyboard, one entry.
    static let shared = PendingEntry()

    private var id: UUID?
    private var commit: (() -> Void)?

    /// Called when a field opens. One keyboard, so one entry at a time.
    func begin(_ id: UUID, commit: @escaping () -> Void) {
        self.id = id
        self.commit = commit
    }

    /// Called when that field closes on its own.
    func end(_ id: UUID) {
        guard self.id == id else { return }
        self.id = nil
        commit = nil
    }

    /// Keeps what is being typed. Nothing to do when no field is open.
    func keep() {
        let pending = commit
        id = nil
        commit = nil
        pending?()
    }
}

extension EnvironmentValues {
    @Entry var pendingEntry: PendingEntry?
}

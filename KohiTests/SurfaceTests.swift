import Foundation
import SwiftUI
import Testing
@testable import Kohi

@MainActor
struct SurfaceTests {
    /// The whole point of the token arriving quietly: `.paper` has to be the
    /// archive exactly as it is today, role by role. If one of these ever
    /// fails, a screen somewhere changed colour without anyone deciding to.
    @Test func paperIsTodaysArchiveExactly() {
        let paper = Surface.paper
        #expect(paper.field == Palette.paper)
        #expect(paper.raised == Palette.paperShade)
        #expect(paper.well == Palette.well)
        #expect(paper.ink == Palette.ink)
        #expect(paper.inkMuted == Palette.inkMuted)
        #expect(paper.hairline == Palette.hairline)
        #expect(!paper.isDark)
    }

    /// A screen that has never heard of the token still gets the archive.
    @Test func theDefaultGroundIsPaper() {
        #expect(EnvironmentValues().surface == .paper)
    }

    /// The scan flow writes `.white` forty times over at nine different
    /// opacities. The ink ground exists to replace that, so it must not bring
    /// pure white along with it — its text is the archive's warm paper.
    @Test func inkCarriesTheArchivesWarmthNotPureWhite() {
        let ink = Surface.ink
        #expect(ink.ink == Palette.paper)
        #expect(ink.field == Palette.scanBackdrop)
        #expect(ink.isDark)
        #expect(ink.ink != Color.white)
    }

    /// Two grounds, and they share no role. A ground that agreed with the other
    /// on anything would be a tint, not a ground.
    @Test func theTwoGroundsAgreeOnNothing() {
        #expect(Surface.paper.field != Surface.ink.field)
        #expect(Surface.paper.ink != Surface.ink.ink)
        #expect(Surface.paper.hairline != Surface.ink.hairline)
        #expect(Surface.paper.well != Surface.ink.well)
        #expect(Surface.paper.raised != Surface.ink.raised)
    }

    /// A ground is never stored, only the name of the one that was chosen.
    @Test func everyNameResolvesToItsGround() {
        #expect(Surface.Name.paper.surface == .paper)
        #expect(Surface.Name.ink.surface == .ink)
        #expect(Surface.Name.allCases.count == 2)
    }
}

@MainActor
struct SurfaceStoreTests {
    private func store() -> (SurfaceStore, UserDefaults) {
        let defaults = UserDefaults(suiteName: "surface-\(UUID().uuidString)")!
        return (SurfaceStore(defaults: defaults), defaults)
    }

    @Test func aFreshInstallOpensOnInk() {
        let (store, _) = store()
        #expect(store.passport == .ink)
    }

    @Test func theChoiceSurvivesARelaunch() {
        let (first, defaults) = store()
        first.passport = .paper
        #expect(SurfaceStore(defaults: defaults).passport == .paper)
    }

    /// A key written by a future build, or a half-finished migration, must not
    /// leave the passport without a ground.
    @Test func anUnreadableChoiceFallsBackToInk() {
        let defaults = UserDefaults(suiteName: "surface-\(UUID().uuidString)")!
        defaults.set("velvet", forKey: SurfaceStore.passportKey)
        #expect(SurfaceStore(defaults: defaults).passport == .ink)
    }
}

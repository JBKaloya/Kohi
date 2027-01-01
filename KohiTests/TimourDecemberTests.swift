import Foundation
import SwiftUI
import Testing
@testable import Kohi

/// Timour's feedback of 8 December 2026: brewing again with another dose and
/// ratio, recipes opening at their own amounts, edits that stay saved, and a
/// grind setting to one decimal.
@Suite(.serialized)
@MainActor
struct TimourDecemberTests {
    private func recipe(_ dose: Double, _ water: Double, parts: [Double] = [0.2, 0.4, 0.4]) -> Recipe {
        var reached = 0.0
        let steps = parts.enumerated().map { index, part -> RecipeStep in
            reached += part
            let mass = index == parts.count - 1 ? water : (water * reached).rounded()
            return RecipeStep(
                at: index * 45,
                action: index == 0 ? .bloom : .pour,
                targetMass: mass,
                untilSeconds: index * 45 + 20
            )
        }
        return Recipe(name: "R", method: .v60, dose: dose, water: water, steps: steps, source: .mine)
    }

    private func session(_ recipe: Recipe, brews: [Brew] = [], setup: SetupStore) -> BrewSession {
        let session = BrewSession(card: CoffeeCard(name: "C", brewMethod: .v60, brews: brews), setup: setup)
        session.apply(recipe: recipe, setup: setup)
        session.goToDial()
        return session
    }

    private func pours(_ steps: [RecipeStep]) -> [Double] {
        var previous = 0.0
        return steps.filter { $0.action != .rinse }.compactMap(\.targetMass).map { mass in
            defer { previous = mass }
            return mass - previous
        }
    }

    // MARK: - T1 · another dose and another ratio

    @Test func doseThenRatioGives192() {
        let setup = BrewJourneySupport.setup()
        let session = session(recipe(10, 150), setup: setup)
        session.set(dose: 12)
        #expect(session.brew.water == 180)
        session.set(ratio: 16)
        session.resizeRecipeToBrew()
        #expect(session.brew.dose == 12)
        #expect(session.brew.water == 192)
        #expect(session.recipe?.dose == 12)
        #expect(session.brew.recipeSnapshot?.dose == 12)
        #expect(session.brew.recipeSnapshot?.water == 192)
    }

    @Test func ratioThenDoseGives192() {
        let setup = BrewJourneySupport.setup()
        let session = session(recipe(10, 150), setup: setup)
        session.set(ratio: 16)
        #expect(session.brew.water == 160)
        session.set(dose: 12)
        #expect(session.brew.water == 192)
        #expect(session.ratio == 16)
    }

    /// Rounding: each scale reading to the half gram, the last one on the water.
    @Test(arguments: [[0.2, 0.4, 0.4], [0.15, 0.25, 0.35, 0.25], [0.33, 0.33, 0.34], [0.2, 0.2, 0.2, 0.2, 0.2]])
    func thePoursAddUpToTheWaterAndKeepTheirShares(parts: [Double]) throws {
        let setup = BrewJourneySupport.setup()
        let original = recipe(10, 150, parts: parts)
        let session = session(original, setup: setup)
        let before = try #require(PourSplit.split(of: original, countsBloom: true)).percents
        for (dose, ratio) in [(12.0, 16.0), (18.3, 15.7), (9.1, 17.0)] {
            session.set(dose: dose)
            session.set(ratio: ratio)
            session.resizeRecipeToBrew()
            let resized = try #require(session.recipe)
            let added = pours(resized.steps)
            #expect(added.reduce(0, +) == session.brew.water)
            #expect(added.allSatisfy { $0 > 0 })
            #expect(PourSplit.split(of: resized, countsBloom: true)?.percents == before)
            let timed = pours(session.timerRecipe(in: setup).steps)
            #expect(timed.reduce(0, +) == session.brew.water)
        }
    }

    @Test func theEditorGives192InBothOrders() {
        let start = recipe(10, 150)
        let doseFirst = PourSplitEditing.settingRatio(
            16, on: PourSplitEditing.settingDose(12, on: start, countsBloom: true), countsBloom: true
        )
        let ratioFirst = PourSplitEditing.settingDose(
            12, on: PourSplitEditing.settingRatio(16, on: start, countsBloom: true), countsBloom: true, ratio: 16
        )
        for edited in [doseFirst, ratioFirst] {
            #expect(edited.dose == 12)
            #expect(edited.water == 192)
            #expect(pours(edited.steps).reduce(0, +) == 192)
            #expect(PourSplit.split(of: edited, countsBloom: true)?.percents == [20, 40, 40])
        }
    }

    @Test func aDoseTakenUpATenthAtATimeDoesNotDrift() {
        let setup = BrewJourneySupport.setup()
        let session = session(recipe(12, 200), setup: setup)
        for tenth in 121...150 { session.set(dose: Double(tenth) / 10) }
        #expect(session.brew.water == 250)
    }

    @Test func goingBackToTheDoseGoesBackToTheRecipe() {
        let setup = BrewJourneySupport.setup()
        let original = recipe(10, 150)
        let session = session(original, setup: setup)
        session.set(dose: 12)
        session.resizeRecipeToBrew()
        session.set(dose: 10)
        session.resizeRecipeToBrew()
        #expect(session.brew.water == 150)
        #expect(session.recipe?.water == 150)
        #expect(session.recipe?.steps.map(\.targetMass) == original.steps.map(\.targetMass))
    }

    /// 12 g / 200 g reads 1:16.7. Opening that field and closing it must not
    /// turn the water into 200.5 g.
    @Test func theRatioReadBackChangesNothing() {
        let setup = BrewJourneySupport.setup()
        let session = session(recipe(12, 200), setup: setup)
        session.set(ratio: session.ratio)
        #expect(session.brew.water == 200)
        let edited = PourSplitEditing.settingRatio(16.7, on: recipe(12, 200), countsBloom: true)
        #expect(edited.water == 200)
    }

    @Test func anEspressoRatioWritesTheShot() {
        let setup = BrewJourneySupport.setup()
        let session = BrewSession(card: CoffeeCard(name: "C"), setup: setup)
        session.brew = Brew(method: .espresso, dose: 18, beverage: 36)
        session.set(ratio: 2.5)
        #expect(session.brew.beverage == 45)
        #expect(session.brew.water == nil)
    }

    @Test func aBrewAgainKeepsTheDoseThatWasWeighed() {
        let setup = BrewJourneySupport.setup()
        let session = session(recipe(10, 150), setup: setup)
        session.set(dose: 12)
        session.set(ratio: 16)
        session.resizeRecipeToBrew()
        session.brewNow(in: setup)
        let again = BrewPrefill.preparedAgain(from: session.brew, setup: setup).brew
        #expect(again.dose == 12)
        #expect(again.water == 192)
        #expect(again.recipeSnapshot?.dose == 12)
    }

    // MARK: - T2 · a recipe opens at its own amounts

    @Test(arguments: [(12.0, 200.0), (18.0, 300.0), (30.0, 500.0)])
    func aRecipeOpensAsWritten(dose: Double, water: Double) {
        let setup = BrewJourneySupport.setup()
        for brews in [[], [Brew(method: .v60, dose: 15, water: 250)]] {
            let session = session(recipe(dose, water), brews: brews, setup: setup)
            #expect(session.brew.dose == dose)
            #expect(session.brew.water == water)
            #expect(pours(session.timerRecipe(in: setup).steps).reduce(0, +) == water)
        }
    }

    @Test func recipesAreListedAsWrittenUntilASizeIsPicked() {
        var filter = RecipeFilterState()
        #expect(filter.size == nil)
        #expect(!filter.isActive)
        filter.size = .twoCups
        #expect(filter.isActive)
    }

    // MARK: - T3 · an edit stays saved

    @Test func anEditIsReadBackFromDisk() throws {
        let name = "timour-\(UUID().uuidString).json"
        defer { try? FileManager.default.removeItem(at: .applicationSupportDirectory.appending(path: name)) }
        let store = RecipeStore(files: JSONFileStore(filename: name))
        var edited = store.add(recipe(15, 250))
        edited = PourSplitEditing.settingDose(12, on: edited, countsBloom: true)
        edited = PourSplitEditing.settingWater(200, on: edited, countsBloom: true)
        edited.steps[1].at = 50
        store.update(edited)
        store.flush()

        let reread = try #require(RecipeStore(files: JSONFileStore(filename: name)).recipe(id: edited.id))
        #expect(reread.dose == 12)
        #expect(reread.water == 200)
        #expect(reread.steps == edited.steps)

        let synced = RecipeRow(recipe: reread, userID: UUID()).toRecipe()
        #expect(synced.dose == 12)
        #expect(synced.water == 200)
        #expect(synced.steps == edited.steps)
    }

    @Test func saveKeepsTheNumberBeingTyped() throws {
        let pending = PendingEntry()
        var dose = 12.0
        pending.begin(UUID()) { dose = 14 }
        pending.keep()
        #expect(dose == 14)
        dose = 12
        pending.keep()
        #expect(dose == 12, "kept once")

        let closed = UUID()
        pending.begin(closed) { dose = 14 }
        pending.end(closed)
        pending.keep()
        #expect(dose == 12, "a field already closed is not written again")

        let sheet = try String(contentsOf: BrewJourneySupport.kohiRoot().appending(path: "Recipes/StepBuilderSheet.swift"), encoding: .utf8)
        #expect(sheet.contains(".environment(\\.pendingEntry, pendingEntry)"))
        #expect(sheet.components(separatedBy: "pendingEntry.keep()").count == 4, "Save, Brew, and another dripper")
    }

    @Test func theRecipePageReadsWhatWasSaved() {
        let name = "timour-\(UUID().uuidString).json"
        let store = RecipeStore(files: JSONFileStore(filename: name))
        let opened = store.add(recipe(15, 250))
        #expect(RecipePage.edited(opened, in: store) == nil)
        var edited = opened
        edited.dose = 12
        store.update(edited)
        #expect(RecipePage.edited(opened, in: store)?.dose == 12)
    }

    @Test func aBrewFromTheRecipePageStartsFromTheRecipeAsWritten() {
        let setup = BrewJourneySupport.setup()
        let written = recipe(12, 200)
        let session = BrewSession(
            card: CoffeeCard(name: "C", brewMethod: .v60),
            recipe: RecipePage.brewed(written),
            size: .twoCups,
            setup: setup
        )
        // Edit opens on this one: renaming it must not rewrite its grams.
        #expect(session.nominalRecipe?.dose == 12)
        #expect(session.nominalRecipe?.water == 200)
    }

    @Test func anEditMadeDuringAPushIsSentAgain() {
        let url = FileManager.default.temporaryDirectory.appending(path: "sync-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let outbox = SyncOutbox(url: url)
        let id = UUID()
        outbox.markDirty(.recipe, id)

        let pushed = outbox.mark(.recipe, id)
        outbox.markDirty(.recipe, id)
        outbox.clearDirty(.recipe, id, ifStill: pushed)
        #expect(outbox.dirtyIDs(.recipe).contains(id))

        outbox.clearDirty(.recipe, id, ifStill: outbox.mark(.recipe, id))
        #expect(!outbox.dirtyIDs(.recipe).contains(id))
    }

    // MARK: - T4 · the grind to one decimal

    private static let mills: [Equipment] = [
        Equipment(kind: .grinder, brand: "X", model: "clicks", adjustment: .clicks),
        Equipment(
            kind: .grinder, brand: "X", model: "range", adjustment: .clicks,
            ranges: [GrindRange(method: .v60, low: 18, high: 36)]
        ),
        Equipment(kind: .grinder, brand: "X", model: "dial", adjustment: .dial),
        Equipment(kind: .grinder, brand: "X", model: "stepless", adjustment: .stepless),
    ]

    @Test(arguments: ["4,3", "4.3"])
    func aDecimalIsKeptOnEveryGrinder(typed: String) throws {
        let number = try #require(NumberText.parse(typed))
        for mill in Self.mills {
            var setting = GrindSetting()
            setting.setValue(
                number,
                span: GrindSpan.make(grinder: mill, method: .v60, current: number),
                grinderId: mill.id
            )
            #expect(setting.value == 4.3, "\(mill.model)")
            let reread = try JSONDecoder().decode(GrindSetting.self, from: JSONEncoder().encode(setting))
            #expect(reread.value == 4.3)
            let brew = Brew(method: .v60, grind: setting)
            #expect(BrewRow(brew: brew, cardID: UUID(), userID: UUID()).grind_value == 4.3)
            #expect(brew.again().grind.value == 4.3)
        }
    }

    @Test func aSecondDecimalIsRounded() {
        var setting = GrindSetting()
        setting.setValue(4.36, span: nil, grinderId: nil)
        #expect(setting.value == 4.4)
    }

    @Test func wholeSettingsReadAsBefore() {
        for mill in Self.mills {
            var setting = GrindSetting()
            setting.setValue(22, span: GrindSpan.make(grinder: mill, method: .v60, current: 22), grinderId: mill.id)
            #expect(setting.value == 22)
        }
        #expect(GrindRange.number(22) == "22")
    }

    @Test func theRailStillLandsOnWholeClicks() throws {
        let span = try #require(GrindSpan.make(grinder: Self.mills[0], method: .v60, current: 4.3))
        #expect(span.high == 10)
        for position in stride(from: 0.0, through: 1, by: 0.07) {
            let value = span.value(at: position)
            #expect(value == value.rounded())
        }
    }

    // MARK: - Brew again

    @Test func theBrewsTabOpensOnBrewAgain() {
        let brews = [Brew(method: .v60, dose: 12, water: 200), Brew(method: .v60, dose: 15, water: 250)]
        let flags = CardDetailSections.Flags(showsProfile: true, tastedCount: 1)
        let some = CardDetailSections.ordered(for: .brews, card: CoffeeCard(name: "C", brews: brews), flags: flags)
        #expect(some.first == .brewAgain)
        let none = CardDetailSections.ordered(for: .brews, card: CoffeeCard(name: "C"), flags: flags)
        #expect(!none.contains(.brewAgain))
    }
}

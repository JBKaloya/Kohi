import Foundation
import Testing
@testable import Kohi

/// Timour's feedback of 15 December 2026: a brew logged afterwards with
/// Brew again opened Steps with every start at 0:00, split masses landing on
/// the wrong pour, accessories gone, and nothing to carry a correction back
/// to the recipe.
@Suite(.serialized)
@MainActor
struct TimourDecember15Tests {
    private let melodrip = UUID()
    private let switchBase = UUID()

    /// 11 g for 165 g: a 45 g bloom and 120 g in pours, with waits between.
    private func recipe165() -> Recipe {
        Recipe(name: "Switch 165", method: .v60, dose: 11, water: 165, seconds: 105, steps: [
            RecipeStep(at: 0, action: .bloom, targetMass: 45, untilSeconds: 10, note: "switch Open", accessoryIDs: [melodrip, switchBase]),
            RecipeStep(at: 10, action: .wait, untilSeconds: 50, note: "Close switch", accessoryIDs: [switchBase]),
            RecipeStep(at: 50, action: .pour, targetMass: 105, untilSeconds: 60, accessoryIDs: [melodrip]),
            RecipeStep(at: 60, action: .wait, untilSeconds: 75),
            RecipeStep(at: 75, action: .pour, targetMass: 165, untilSeconds: 90),
            RecipeStep(at: 90, action: .wait, untilSeconds: 105, note: "Switch closed"),
        ], source: .mine)
    }

    /// 15 g for 250 g in four services: bloom and three pours.
    private func recipe250() -> Recipe {
        Recipe(name: "Four", method: .v60, dose: 15, water: 250, seconds: 180, steps: [
            RecipeStep(at: 0, action: .bloom, targetMass: 40, untilSeconds: 15, note: "wet it all"),
            RecipeStep(at: 15, action: .wait, untilSeconds: 45),
            RecipeStep(at: 45, action: .pour, targetMass: 110, untilSeconds: 60),
            RecipeStep(at: 60, action: .wait, untilSeconds: 80),
            RecipeStep(at: 80, action: .pour, targetMass: 180, untilSeconds: 95, accessoryIDs: [melodrip]),
            RecipeStep(at: 95, action: .wait, untilSeconds: 115),
            RecipeStep(at: 115, action: .pour, targetMass: 250, untilSeconds: 130),
            RecipeStep(at: 130, action: .wait, untilSeconds: 180, note: "drawdown"),
        ], source: .mine)
    }

    private struct Fixture {
        let setup: SetupStore
        let store: RecipeStore
        var card: CoffeeCard
        let recipe: Recipe
        let file: String
    }

    private func fixture(_ recipe: Recipe) -> Fixture {
        let file = "timour15-\(UUID().uuidString).json"
        let store = RecipeStore(files: JSONFileStore(filename: file))
        let stored = store.add(recipe)
        return Fixture(
            setup: BrewJourneySupport.setup(),
            store: store,
            card: CoffeeCard(name: "C", brewMethod: .v60),
            recipe: stored,
            file: file
        )
    }

    private func remove(_ fixture: Fixture) {
        try? FileManager.default.removeItem(at: .applicationSupportDirectory.appending(path: fixture.file))
    }

    /// A brew of the recipe logged without the timer, as kept on the card.
    private func firstBrew(_ fixture: inout Fixture) -> Brew {
        let session = BrewSession(card: fixture.card, recipe: fixture.recipe, start: .dial, setup: fixture.setup)
        session.alreadyBrewed(in: fixture.setup)
        fixture.card.brews.insert(session.brew, at: 0)
        return session.brew
    }

    /// Brew again from a past brew, as CardDetailView opens it.
    private func again(from last: Brew, _ fixture: Fixture) -> BrewSession {
        let prepared = BrewPrefill.preparedAgain(from: last, setup: fixture.setup)
        let recipe = last.recipeSnapshot.map(Recipe.init(snapshot:))
        return BrewSession(
            card: fixture.card,
            recipe: recipe,
            existing: prepared.brew,
            start: .dial,
            lastApplication: prepared.application,
            setup: fixture.setup
        )
    }

    private func draft(_ session: BrewSession) -> Recipe {
        var draft = BrewStepsDraft.recipe(for: session.brew, card: session.card, fallbackName: "Express")
        draft.steps.removeAll { $0.action == .rinse }
        return draft
    }

    /// Times that run forward: no 0:00–0:00, no end before its start, no
    /// step starting before the one before it ends.
    private func expectChained(_ steps: [RecipeStep], sourceLocation: SourceLocation = #_sourceLocation) {
        for (index, step) in steps.enumerated() {
            if let until = step.untilSeconds {
                #expect(until > step.at, "step \(index + 1) ends at or before it starts", sourceLocation: sourceLocation)
            }
            if index > 0 {
                let previous = steps[index - 1]
                #expect(step.at >= (previous.untilSeconds ?? previous.at), "step \(index + 1) overlaps the one before", sourceLocation: sourceLocation)
            }
        }
    }

    /// The water each step adds, waits included as nil.
    private func added(_ steps: [RecipeStep]) -> [Double?] {
        var reached = 0.0
        return steps.map { step in
            guard step.action.acceptsMass, let mass = step.targetMass else { return nil }
            defer { reached = mass }
            return mass - reached
        }
    }

    /// Grams typed on a service, as StepBuilderSheet's split does it.
    private func type(grams: Double, on index: Int, _ draft: inout Recipe) throws {
        let split = try #require(PourSplit.split(of: draft, countsBloom: true))
        let total = try #require(RecipeScaling.liquid(of: draft))
        let shares = PourSplit.setting(share: grams / split.base, at: index, in: split.services.map(\.share))
        draft.steps = PourSplit.applying(shares: shares, to: draft.steps, total: total, countsBloom: true)
    }

    /// A percentage typed on a service.
    private func type(percent: Double, on index: Int, _ draft: inout Recipe) throws {
        let split = try #require(PourSplit.split(of: draft, countsBloom: true))
        let total = try #require(RecipeScaling.liquid(of: draft))
        let shares = PourSplit.setting(share: percent / 100, at: index, in: split.services.map(\.share))
        draft.steps = PourSplit.applying(shares: shares, to: draft.steps, total: total, countsBloom: true)
    }

    // MARK: - Times

    @Test func brewAgainOpensStepsOnTheRecipeOwnTimes() {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let last = firstBrew(&fixture)
        let session = again(from: last, fixture)
        session.alreadyBrewed(in: fixture.setup)

        let steps = draft(session).steps
        #expect(steps.map(\.at) == [0, 10, 50, 60, 75, 90])
        #expect(steps.map(\.untilSeconds) == [10, 50, 60, 75, 90, 105])
        expectChained(steps)
    }

    @Test func aTimedBrewIsCopiedWithoutItsStepsSoTheTimerCannotDoubleThem() {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        var timed = firstBrew(&fixture)
        timed.actualSteps = recipe165().steps.enumerated().map { index, step in
            BrewStep(index: index, action: step.action, at: step.at + 2, mass: step.targetMass, targetAt: step.untilSeconds, targetMass: step.targetMass, note: step.note)
        }
        timed.actualSource = .timer
        fixture.card.brews[0] = timed

        let session = again(from: timed, fixture)
        #expect(session.brew.actualSteps.isEmpty)
        #expect(session.brew.actualSource == .none)
        session.alreadyBrewed(in: fixture.setup)
        #expect(draft(session).steps.map(\.at) == [0, 10, 50, 60, 75, 90])
    }

    @Test func aTimedBrewStillOpensOnWhatWasDoneWithItsAccessories() {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        var timed = firstBrew(&fixture)
        timed.actualSteps = recipe165().steps.enumerated().map { index, step in
            BrewStep(index: index, action: step.action, at: step.at + 2, mass: step.targetMass, targetAt: step.untilSeconds, targetMass: step.targetMass, note: step.note)
        }
        timed.actualSource = .timer

        let steps = BrewStepsDraft.steps(for: timed)
        #expect(steps.map(\.at) == [2, 12, 52, 62, 77, 92])
        #expect(steps[0].accessoryIDs == [melodrip, switchBase])
        #expect(steps[2].accessoryIDs == [melodrip])
        expectChained(steps)
    }

    /// The rule for missing times, on a brew that kept no plan: a step at
    /// 0:00 after the first starts where the one before ends, and an end at
    /// its own start is left empty.
    @Test func missingTimesStartWhereTheStepBeforeEnds() {
        var brew = Brew(method: .v60, dose: 11, water: 165)
        brew.plannedSteps = recipe165().steps.enumerated().map { index, step in
            BrewStep(index: index, action: step.action, at: 0, targetAt: step.untilSeconds ?? step.at, targetMass: step.targetMass, note: step.note)
        }
        var steps = BrewStepsDraft.steps(for: brew)
        #expect(steps.map(\.at) == [0, 10, 50, 60, 75, 90])
        #expect(steps.map(\.untilSeconds) == [10, 50, 60, 75, 90, 105])

        steps = BrewStepsDraft.chained([
            RecipeStep(at: 0, action: .bloom, targetMass: 40, untilSeconds: 0),
            RecipeStep(at: 30, action: .pour, targetMass: 100, untilSeconds: 30),
        ])
        #expect(steps.map(\.untilSeconds) == [nil, nil])
        #expect(steps.map(\.at) == [0, 30])
    }

    /// Valid times are kept as written, on every bundled recipe.
    @Test func validTimesAreKeptAsWritten() {
        for recipe in ReferenceBase.recipes {
            let steps = recipe.steps.filter { $0.action != .rinse }
            let chained = BrewStepsDraft.chained(steps)
            #expect(chained.map(\.at) == steps.map(\.at), "\(recipe.name)")
        }
        let own = recipe165().steps
        #expect(BrewStepsDraft.chained(own) == own)
    }

    /// It's done lists the plan under As brewed at its own times, not every
    /// row at 0:00, and lists what was recorded once something is.
    @Test func asBrewedListsThePlanAtItsOwnTimes() {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        let rows = BrewStepsDraft.shown(for: session.brew)
        #expect(rows.map(\.at) == [0, 10, 50, 60, 75, 90])
        #expect(rows.map(\.targetMass) == [45, nil, 105, nil, 165, nil])
        #expect(rows.map(\.id) == BrewStepsDraft.shown(for: session.brew).map(\.id))

        var timed = session.brew
        timed.actualSteps = [BrewStep(index: 0, action: .bloom, at: 3, mass: 44, targetAt: 10, targetMass: 45)]
        timed.actualSource = .timer
        #expect(BrewStepsDraft.shown(for: timed) == timed.actualSteps)
    }

    // MARK: - Masses

    @Test func eachPourTakesItsOwnMassInGrams() throws {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        var draft = draft(session)

        try type(grams: 45, on: 0, &draft)
        #expect(added(draft.steps) == [45, nil, 60, nil, 60, nil])
        try type(grams: 50, on: 1, &draft)
        #expect(added(draft.steps) == [45, nil, 50, nil, 70, nil])
        #expect(draft.steps.compactMap(\.targetMass).max() == 165)
        expectChained(draft.steps)
    }

    @Test func eachPourTakesItsOwnMassInPercentAndAcrossATotalChange() throws {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        var draft = draft(session)

        try type(percent: 30, on: 0, &draft)
        let afterPercent = added(draft.steps)
        #expect(afterPercent[0] == 49.5)
        #expect(afterPercent.compactMap { $0 }.reduce(0, +) == 165)
        #expect(afterPercent.compactMap { $0 }.allSatisfy { $0 > 0 })

        let shares = PourSplitEditing.holding(nil, in: draft.steps, countsBloom: true)
        draft = PourSplitEditing.settingWater(180, on: draft, countsBloom: true, shares: shares)
        let afterTotal = added(draft.steps)
        #expect(afterTotal.compactMap { $0 }.reduce(0, +) == 180)
        #expect(afterTotal[1] == nil && afterTotal[3] == nil && afterTotal[5] == nil)
        #expect(try #require(PourSplit.split(of: draft, countsBloom: true)).percents[0] == 30)
        #expect(draft.steps.compactMap(\.targetMass).max() == 180)
    }

    /// Another number of steps: four services, then three and five.
    @Test func anotherNumberOfStepsKeepsWaitsNotesAndTotals() throws {
        var fixture = fixture(recipe250())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        var draft = draft(session)
        #expect(draft.steps.map(\.at) == recipe250().steps.map(\.at))
        #expect(draft.steps[4].accessoryIDs == [melodrip])

        try type(grams: 50, on: 0, &draft)
        #expect(added(draft.steps) == [50, nil, 70, nil, 70, nil, 60, nil])

        for count in [3, 5] {
            let steps = PourSplit.restructuring(draft.steps, dose: 15, water: 250, count: count, countsBloom: true, targetTime: 180)
            let pours = steps.filter { PourSplit.carriesWater($0.action) }
            #expect(pours.count == count)
            #expect(pours.last?.targetMass == 250)
            #expect(steps.filter { $0.action == .wait }.count == 4)
            #expect(steps.contains { $0.note == "drawdown" })
            #expect(added(steps).compactMap { $0 }.allSatisfy { $0 > 0 })
        }
    }

    // MARK: - What is carried over

    @Test func notesAndAccessoriesCarryOver() {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        let steps = draft(session).steps
        #expect(steps.map(\.note) == ["switch Open", "Close switch", "", "", "", "Switch closed"])
        #expect(steps.map(\.accessoryIDs) == [[melodrip, switchBase], [switchBase], [melodrip], [], [], []])
    }

    /// Save in Steps keeps each end and accessory; reopening shows them, and
    /// the next Brew again starts from the corrections.
    @Test func aCorrectionIsKeptOnReopeningAndOnTheNextBrewAgain() throws {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        var edited = draft(session)
        edited.steps[2].at = 45
        edited.steps[2].untilSeconds = 58
        try type(grams: 40, on: 0, &edited)
        BrewStepsDraft.apply(edited, to: &session.brew)

        #expect(draft(session).steps == edited.steps)
        fixture.card.brews.insert(session.brew, at: 0)
        let next = again(from: session.brew, fixture)
        next.alreadyBrewed(in: fixture.setup)
        let reopened = draft(next).steps
        #expect(reopened.map(\.at) == [0, 10, 45, 60, 75, 90])
        #expect(reopened.map(\.untilSeconds) == [10, 50, 58, 75, 90, 105])
        #expect(added(reopened) == [40, nil, 60, nil, 65, nil])
        #expect(reopened[0].accessoryIDs == [melodrip, switchBase])
    }

    /// The 8 December link: brewing again at 12 g, the steps follow the
    /// resized snapshot to 180 g instead of stopping at 165 g.
    @Test func brewAgainAtAnotherDoseReachesTheNewWater() {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.set(dose: 12)
        session.resizeRecipeToBrew()
        session.alreadyBrewed(in: fixture.setup)
        let draft = draft(session)
        #expect(draft.water == 180)
        #expect(draft.steps.compactMap(\.targetMass).max() == 180)
        #expect(draft.steps.map(\.at) == [0, 10, 50, 60, 75, 90])
    }

    // MARK: - Updating the recipe

    @Test func nothingIsOfferedWhenNothingChanged() {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        #expect(RecipeUpdateOffer.proposal(for: session.brew, opening: session.openingPlan, stored: fixture.recipe) == nil)
    }

    @Test func onlyThisBrewKeepsTheRecipeAndAsksAgainOnlyForNewCorrections() throws {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        var edited = draft(session)
        try type(grams: 40, on: 0, &edited)
        BrewStepsDraft.apply(edited, to: &session.brew)

        let stored = try #require(fixture.store.recipe(id: fixture.recipe.id))
        #expect(RecipeUpdateOffer.proposal(for: session.brew, opening: session.openingPlan, stored: stored) != nil)
        // Only this brew: the brew keeps its corrections, the recipe is untouched.
        #expect(added(session.brew.recipeSnapshot?.steps ?? []).first == 40)
        let untouched = try #require(fixture.store.recipe(id: fixture.recipe.id))
        #expect(untouched.steps == fixture.recipe.steps)
        #expect(untouched.updatedAt == fixture.recipe.updatedAt)

        // Brew again from it: the corrections come back, and are not asked about again…
        fixture.card.brews.insert(session.brew, at: 0)
        let next = again(from: session.brew, fixture)
        next.alreadyBrewed(in: fixture.setup)
        #expect(added(draft(next).steps).first == 40)
        #expect(RecipeUpdateOffer.proposal(for: next.brew, opening: next.openingPlan, stored: untouched) == nil)
        // …until a new one is made.
        var more = draft(next)
        more.steps[4].untilSeconds = 95
        BrewStepsDraft.apply(more, to: &next.brew)
        #expect(RecipeUpdateOffer.proposal(for: next.brew, opening: next.openingPlan, stored: untouched) != nil)
    }

    @Test func updateTheRecipeKeepsItThroughDiskAndSync() throws {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let sink = RecordingSink()
        fixture.store.sink = sink
        let session = again(from: firstBrew(&fixture), fixture)
        session.set(dose: 12)
        session.resizeRecipeToBrew()
        session.alreadyBrewed(in: fixture.setup)
        var edited = draft(session)
        edited.steps[2].untilSeconds = 62
        BrewStepsDraft.apply(edited, to: &session.brew)

        let stored = try #require(fixture.store.recipe(id: fixture.recipe.id))
        let offer = try #require(RecipeUpdateOffer.proposal(for: session.brew, opening: session.openingPlan, stored: stored))
        #expect(offer.id == fixture.recipe.id)
        #expect(offer.name == "Switch 165")
        fixture.store.update(offer)
        fixture.store.flush()

        #expect(sink.ids.contains(fixture.recipe.id))
        let reread = try #require(RecipeStore(files: JSONFileStore(filename: fixture.file)).recipe(id: fixture.recipe.id))
        #expect(reread.dose == 12)
        #expect(reread.water == 180)
        #expect(reread.steps.map(\.untilSeconds) == [10, 50, 62, 75, 90, 105])
        #expect(reread.steps[0].accessoryIDs == [melodrip, switchBase])
        // An older copy coming back from the server does not undo it.
        var remote = fixture.recipe
        remote.updatedAt = .distantPast
        fixture.store.merge([remote])
        #expect(fixture.store.recipe(id: fixture.recipe.id)?.water == 180)
        // Opening the recipe again reads the update.
        #expect(RecipePage.edited(fixture.recipe, in: fixture.store)?.water == 180)
        // And the brew that made it has nothing left to offer.
        #expect(RecipeUpdateOffer.proposal(for: session.brew, opening: session.openingPlan, stored: reread) == nil)
    }

    @Test func aRecipeFromTheProsIsNeverOffered() throws {
        var fixture = fixture(recipe165())
        defer { remove(fixture) }
        let session = again(from: firstBrew(&fixture), fixture)
        session.alreadyBrewed(in: fixture.setup)
        var edited = draft(session)
        try type(grams: 40, on: 0, &edited)
        BrewStepsDraft.apply(edited, to: &session.brew)
        var pro = fixture.recipe
        pro.source = .reference
        #expect(RecipeUpdateOffer.proposal(for: session.brew, opening: session.openingPlan, stored: pro) == nil)
    }
}

@MainActor
private final class RecordingSink: ArchiveChangeSink {
    var ids: [UUID] = []
    func changed(_ kind: EntityKind, id: UUID) { ids.append(id) }
    func deleted(_ kind: EntityKind, id: UUID) {}
}

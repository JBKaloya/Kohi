import CoreGraphics
import Foundation
import Testing
@testable import Kohi

/// Lot 8: the call with Timour of 29 December 2026.
private enum Lot8 {
    /// The recipe of the call: 15 g, 150 g, five clicks, valve closed then
    /// opened at 0:30, three pours, done at 2:00.
    static var steps: [RecipeStep] {
        [
            RecipeStep(at: 0, action: .bloom, targetMass: 50, untilSeconds: 10, valves: [ValveTurn(.closed, after: 0)]),
            RecipeStep(at: 10, action: .wait, untilSeconds: 45, valves: [ValveTurn(.open, after: 20)]),
            RecipeStep(at: 45, action: .pour, targetMass: 130, untilSeconds: 60),
            RecipeStep(at: 60, action: .wait, untilSeconds: 75),
            RecipeStep(at: 75, action: .pour, targetMass: 150, untilSeconds: 85),
            RecipeStep(at: 85, action: .drawdown, untilSeconds: 120),
        ]
    }

    static func setup() -> SetupStore {
        SetupStore(files: JSONDocumentStore(filename: "lot8-\(UUID().uuidString).json"))
    }
}

struct Lot8TimeTests {
    @Test(arguments: [("130", 90), ("5", 5), ("45", 45), ("090", 90), ("1000", 600)])
    func digitsReadAsAClock(_ typed: String, _ seconds: Int) {
        #expect(TimeText.seconds(typed) == seconds)
    }

    @Test func threeKeysMakeOneThirty() {
        var digits = ""
        for key in ["1", "3", "0"] {
            digits = TimeText.digits(after: TimeText.typed(digits) + key, from: digits)
        }
        #expect(TimeText.typed(digits) == "1:30")
        #expect(TimeText.string(90) == "1:30")
    }

    @Test func aWaitAfterAPourFillsTheGap() {
        let steps = [
            RecipeStep(at: 0, action: .pour, targetMass: 50, untilSeconds: 10),
            RecipeStep(at: 45, action: .pour, targetMass: 130, untilSeconds: 60),
        ]
        let next = StepEditing.inserting(.wait, after: 0, in: steps, water: 150)
        #expect(next[1].at == 10)
        #expect(next[1].untilSeconds == 45)
        #expect(next[2].at == 45)
    }

    @Test func aNewPourBringsTheWaterLeft() {
        let next = StepEditing.appending(.pour, to: Array(Lot8.steps.prefix(4)), water: 150)
        #expect(StepEditing.added(next).last == 20)
        #expect(next.last?.targetMass == 150)
    }

    @Test func aLongerStepPushesAllThatFollows() {
        let next = StepEditing.settingUntil(20, at: 0, in: Lot8.steps)
        #expect(next.map(\.at) == [0, 20, 55, 70, 85, 95])
        #expect(StepEditing.total(of: next, typed: nil) == 130)
    }

    @Test func theTimeIsTheEndOfTheLastStep() {
        var recipe = Recipe(name: "R", method: .v60, dose: 15, water: 150, seconds: 180, steps: Lot8.steps)
        #expect(recipe.totalSeconds == 120)
        #expect(recipe.timedBySteps().seconds == 120)
        recipe.steps = []
        #expect(recipe.totalSeconds == 180)
    }

    @Test func changingOnePourKeepsTheOthers() {
        let next = StepEditing.settingAdded(60, at: 2, in: Lot8.steps)
        #expect(next[2].targetMass == 110)
        #expect(StepEditing.added(next)[4] == 20)
        #expect(next[4].targetMass == 130)
    }
}

struct Lot8ClockTests {
    /// Seen in the simulator: Pour 2, written at 0:30, came on at 0:20.
    @Test func aGapBetweenTwoStepsIsWaitedFor() throws {
        let steps = [
            RecipeStep(at: 0, action: .pour, targetMass: 50, untilSeconds: 20),
            RecipeStep(at: 30, action: .pour, targetMass: 100, untilSeconds: 50),
        ]
        #expect(GuidedClock.passages(from: 0, elapsed: 25, steps: steps, total: 50).isEmpty)
        #expect(GuidedClock.isBetween(after: 0, in: steps, elapsed: 25, total: 50))
        #expect(!GuidedClock.isBetween(after: 0, in: steps, elapsed: 19, total: 50))
        #expect(!GuidedClock.isBetween(after: 1, in: steps, elapsed: 50, total: 50))
        #expect(GuidedClock.passages(from: 0, elapsed: 30, steps: steps, total: 50) == [.init(index: 0, at: 20, next: 30)])
        let next = try #require(GuidedClock.next(steps: steps, index: 0, elapsed: 5, total: 50))
        #expect(GuidedClock.line(next, steps: steps) == "Next: Pour 2 · 50 g at 0:30")
        #expect(GuidedClock.changes(steps: steps, total: 50) == [20, 30, 50])
    }

    private let changes = GuidedClock.changes(steps: Lot8.steps, total: 120)

    @Test func theValveIsAChangeOfItsOwn() {
        #expect(changes.contains(30))
        #expect(changes.contains(45))
        #expect(changes.contains(120))
    }

    @Test func soundComesThreeSecondsBeforeAndAtTheChange() {
        #expect(GuidedClock.cue(from: 26.9, to: 27.05, changes: changes) == .soon)
        #expect(GuidedClock.cue(from: 29.95, to: 30.05, changes: changes) == .change)
        #expect(GuidedClock.cue(from: 31, to: 31.1, changes: changes) == nil)
    }

    @Test func theNextLineSaysWhatAndWhen() throws {
        let valve = try #require(GuidedClock.next(steps: Lot8.steps, index: 1, elapsed: 12, total: 120))
        #expect(GuidedClock.line(valve, steps: Lot8.steps) == "Next: Open valve at 0:30")
        let pour = try #require(GuidedClock.next(steps: Lot8.steps, index: 1, elapsed: 31, total: 120))
        #expect(GuidedClock.line(pour, steps: Lot8.steps).contains("Pour 1 · 80 g at 0:45"))
        #expect(GuidedClock.countdown(to: pour, elapsed: 41) == 4)
        #expect(GuidedClock.countdown(to: pour, elapsed: 35) == nil)
    }
}

struct Lot8ValveTests {
    /// Seen in the simulator on 1 January: two touches on + lost the valve
    /// and made a bloom and two pours out of three.
    @Test func morePoursKeepTheValveAndAddNoBloom() {
        let one = DefaultSequence.make(family: .handBrew, brewerType: .immersionSwitch, dose: 15, water: 150, targetTime: 180)
        var steps = one
        for count in [2, 3] {
            steps = PourSplit.restructuring(steps, dose: 15, water: 150, count: count, countsBloom: true, targetTime: 180)
            #expect(steps.filter { $0.action == .pour }.count == count)
        }
        #expect(!steps.contains { $0.action == .bloom })
        #expect(steps.filter { $0.action == .pour }.map(\.targetMass) == [50, 100, 150])
        #expect(ValveTimeline.start(of: steps) == .closed)
        #expect(ValveTimeline.turns(in: steps).map(\.at) == [120])
        #expect(zip(steps, steps.dropFirst()).allSatisfy { ($0.untilSeconds ?? $0.at) <= $1.at })
    }

    @Test func manyPoursPushTheOpeningAfterTheLast() {
        let one = DefaultSequence.make(family: .handBrew, brewerType: .immersionSwitch, dose: 15, water: 300, targetTime: 180)
        let six = PourSplit.restructuring(one, dose: 15, water: 300, count: 6, countsBloom: true, targetTime: 180)
        #expect(six.filter { $0.action == .pour }.count == 6)
        #expect(ValveTimeline.turns(in: six).map(\.at) == [170])
        #expect(six.last?.action == .drawdown)
    }

    @Test func aPourTakenAwayLeavesItsValve() {
        let steps = [
            RecipeStep(at: 0, action: .pour, targetMass: 50, untilSeconds: 20, valves: [ValveTurn(.closed, after: 0)]),
            RecipeStep(at: 30, action: .pour, targetMass: 100, untilSeconds: 50),
            RecipeStep(at: 60, action: .pour, targetMass: 150, untilSeconds: 80, valves: [ValveTurn(.open, after: 5)]),
        ]
        let two = PourSplit.restructuring(steps, dose: 15, water: 150, count: 2, countsBloom: true, targetTime: 120)
        #expect(two.count == 2)
        #expect(ValveTimeline.turns(in: two).map(\.at) == [65])
    }

    @Test func theStateFollowsTheTurns() {
        #expect(ValveTimeline.start(of: Lot8.steps) == .closed)
        #expect(ValveTimeline.state(of: Lot8.steps, at: 29) == .closed)
        #expect(ValveTimeline.state(of: Lot8.steps, at: 30) == .open)
    }

    @Test func aTypedMomentMovesTheTurnToItsStep() {
        let turn = ValveTurn(.open, after: 20)
        let next = ValveTimeline.moving(turn, of: 1, to: 50, in: Lot8.steps)
        #expect(next[1].valves == nil)
        #expect(next[2].valves == [ValveTurn(.open, after: 5)])
    }

    @Test func aRemovedTurnLeavesNothingBehind() {
        let next = ValveTimeline.replacing(ValveTurn(.open, after: 20), with: nil, at: 1, in: Lot8.steps)
        #expect(next[1].valves == nil)
        #expect(ValveTimeline.state(of: next, at: 100) == .closed)
    }

    @Test func aSwitchStartsClosedAndOpensToDrain() {
        let recipe = DefaultSequence.filling(
            Recipe(name: "S", method: .filter, dose: 15, water: 250), type: .immersionSwitch
        )
        #expect(ValveTimeline.start(of: recipe.steps) == .closed)
        let last = recipe.steps.last
        #expect(last?.action == .drawdown)
        #expect(ValveTimeline.state(of: recipe.steps, at: Double(last?.at ?? 0)) == .open)
    }
}

struct Lot8NamingTests {
    @Test func theBloomIsNotAPour() {
        #expect(StepNaming.titles(for: Lot8.steps) == ["Bloom", "Wait", "Pour 1", "Wait", "Pour 2", "Drawdown"])
        #expect(StepNaming.pourNumber(at: 0, in: Lot8.steps) == nil)
        #expect(StepNaming.pourNumber(at: 2, in: Lot8.steps) == 1)
        #expect(StepNaming.pourNumber(at: 1, in: Lot8.steps) == nil)
    }

    @Test func theSummaryNamesTheValve() {
        let recipe = Recipe(name: "R", method: .v60, dose: 15, water: 150, steps: Lot8.steps)
        #expect(StepsSummary.headline(recipe).hasPrefix("6 steps"))
        #expect(StepsSummary.lines(recipe).contains { $0.time == "0:30" && $0.title == "Valve open" })
        #expect(StepsSummary.lines(recipe).contains { $0.title == "Pour 1" && $0.grams == "80 g" })
    }
}

struct Lot8GrindTests {
    @Test(arguments: [("zp6 5", 5.0), ("ZP6 : 5 clicks", 5), ("C40 22", 22), ("5", 5)])
    func theNumberIsTheSettingNotTheGrinder(_ text: String, _ value: Double) {
        #expect(GrindSetting.parse(text)?.value == value)
    }

    @Test func theWordsLeadWithTheNumber() {
        let zp6 = Equipment(kind: .grinder, brand: "1Zpresso", model: "ZP6 Special", adjustment: .clicks)
        let recipe = RecipeGrind.setting(5, on: zp6, in: Recipe(name: "R", method: .v60))
        #expect(recipe.grindLabel == "5 clicks · 1Zpresso ZP6 Special")
        #expect(recipe.grind?.grinderId == zp6.id)
        #expect(GrindSetting.parse(recipe.grindLabel)?.value == 5)
    }
}

struct Lot8MethodTests {
    private let filter = Recipe(name: "Mine", method: .v60, dose: 15, water: 150, temperature: 93, seconds: 120, steps: Lot8.steps, brewerType: .v60)

    @Test func espressoAndBackChangesNothing() {
        var memory = MethodMemory()
        let espresso = memory.switching(filter, to: .espresso)
        #expect(espresso.method == .espresso)
        #expect(espresso.water == nil)
        #expect(espresso.beverage == 30)
        let back = memory.switching(espresso, to: .v60)
        #expect(back.steps == filter.steps)
        #expect(back.water == 150)
        #expect(back.dose == 15)
        #expect(back.seconds == 120)
        #expect(back.temperature == 93)
    }

    @Test func aDoseChangedMeanwhileIsKept() {
        var memory = MethodMemory()
        var espresso = memory.switching(filter, to: .espresso)
        espresso.dose = 18
        #expect(memory.switching(espresso, to: .v60).dose == 18)
    }

    @Test func betweenFiltersTheWaterStays() {
        var memory = MethodMemory()
        let flat = memory.switching(filter, to: .flat)
        #expect(flat.method == .filter)
        #expect(flat.brewerKind == .flat)
        #expect(flat.water == 150)
        #expect(flat.steps == filter.steps)
    }

    @Test func everyDripperHasOneFamily() {
        for type in BrewerType.allCases {
            #expect(RecipeFamily.allCases.filter { $0.types.contains(type) }.count == 1)
        }
        #expect(RecipeFamily.pourOver.types(owned: [.immersionSwitch]).first == .immersionSwitch)
    }
}

struct Lot8RoundTripTests {
    @Test func anOldRecipeStillReads() throws {
        let recipe = Recipe(name: "Old", method: .v60, dose: 15, water: 150, steps: [RecipeStep(at: 0, action: .pour, targetMass: 150, untilSeconds: 30)])
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(recipe)) as? [String: Any])
        object["brewerType"] = nil
        object["grind"] = nil
        let read = try JSONDecoder().decode(Recipe.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(read.brewerType == nil)
        #expect(read.grind == nil)
        #expect(read.brewerKind == .v60)
        #expect(read.steps.first?.valves == nil)
    }

    @Test func theCallsRecipeReadsBackAsWritten() {
        let recipe = Recipe(name: "Call", method: .v60, dose: 15, water: 150, seconds: 120, steps: Lot8.steps, brewerType: .v60)
        var brew = Brew(method: .v60, dose: 15, water: 150)
        brew.recipeSnapshot = recipe.brewLink().snapshot
        // What the timer records when each step passes at its time.
        brew.actualSteps = Lot8.steps.enumerated().map { index, step in
            BrewStep(
                index: index, action: step.action, at: step.untilSeconds ?? step.at,
                targetAt: step.at, targetMass: step.targetMass, startedAt: step.at, valves: step.valves
            )
        }
        let read = BrewStepsDraft.steps(for: brew)
        #expect(read.map(\.at) == Lot8.steps.map(\.at))
        #expect(read.map(\.untilSeconds) == Lot8.steps.map(\.untilSeconds))
        #expect(read.map(\.targetMass) == Lot8.steps.map(\.targetMass))
        #expect(read.map(\.valves) == Lot8.steps.map(\.valves))
    }

    @Test func dropsTravelWithTheWater() {
        var water = WaterProfile(name: "Timour", source: .recipe, tds: 90)
        water.setDrops(3, of: .magnesium)
        water.setDrops(1, of: .calcium)
        water.setDrops(2, of: .potassium)
        let row = WaterProfileRow(profile: water, userID: UUID())
        #expect(row.toWaterProfile().drops == water.drops)
        #expect(water.dropsLine == "3 magnesium, 1 calcium, 2 potassium drops")
        water.setDrops(nil, of: .calcium)
        #expect(water.drops(of: .calcium) == nil)
    }
}

struct Lot8CoffeeRecipesTests {
    @Test func theTabListsThoseMadeForItAndThoseBrewedWithIt() {
        var card = CoffeeCard(name: "Chelbesa")
        let own = Recipe(name: "Own", method: .v60, dose: 15, water: 250, cardID: card.id, createdAt: Date(timeIntervalSince1970: 100))
        let used = Recipe(name: "Used", method: .v60, dose: 15, water: 250, createdAt: Date(timeIntervalSince1970: 50))
        let other = Recipe(name: "Other", method: .v60, dose: 15, water: 250)
        var brew = Brew(date: Date(timeIntervalSince1970: 200), method: .v60, dose: 15, water: 250)
        brew.recipeID = used.id
        brew.ratingHalves = 9
        card.brews = [brew]
        let rows = CoffeeRecipeList.rows(for: card, recipes: [own, other, used])
        #expect(rows.map(\.recipe.name) == ["Used", "Own"])
        #expect(rows.first?.ratingLabel == "★ 4.5")
        #expect(rows.last?.ratingLabel == nil)
    }
}

struct Lot8CurrencyTests {
    private func place(_ country: String?) -> Place {
        Place(name: "Koffee Mameya", address: "", latitude: 0, longitude: 0, country: country)
    }

    @Test(arguments: ["Japan", "Japon", "JP"])
    func thePlaceSaysTheCurrency(_ country: String) {
        #expect(LocalCurrency.currency(for: place(country)) == "JPY")
    }

    @Test func aPlaceWithoutACountrySaysNothing() {
        #expect(LocalCurrency.currency(for: place(nil)) == nil)
        #expect(LocalCurrency.currency(for: nil) == nil)
    }

    @Test func aCupInTokyoIsNotInPounds() {
        var draft = TastingDraft()
        draft.currency = "GBP"
        draft.choose(place("Japan"), nil)
        draft.followPlace()
        #expect(draft.currency == "JPY")
        #expect(draft.currencyProposal == nil)
    }

    @Test func aPriceAlreadyThereIsAskedAbout() {
        var draft = TastingDraft()
        draft.currency = "GBP"
        draft.priceText = "3.50"
        draft.choose(place("Japan"), nil)
        draft.followPlace()
        #expect(draft.currency == "GBP")
        #expect(draft.currencyProposal == "JPY")
        draft.chooseCurrency("GBP")
        #expect(draft.currencyProposal == nil)
    }
}

struct Lot8TextTests {
    @Test(arguments: [
        ("Finca &amp;amp; Co", "Finca & Co"), ("Caf&eacute;", "Café"), ("L&#39;Alch&#xe9;miste", "L'Alchémiste"),
        ("Salt & Pepper; fine", "Salt & Pepper; fine"), ("A &unknown; B", "A &unknown; B"),
    ])
    func entitiesAreDecoded(_ raw: String, _ clean: String) {
        #expect(CatalogueText.decoded(raw) == clean)
    }

    @Test func aHeadingReadWithItsValueGoes() {
        #expect(CatalogueText.process("Process/ *EL5iz: Traditional Washed") == "Traditional Washed")
        #expect(CatalogueText.process("Washed") == "Washed")
        #expect(CatalogueText.process("Natural: 72h") == "Natural: 72h")
    }

    @Test func theBrandIsSaidOnce() {
        #expect(Equipment(kind: .brewer, brand: "UFO", model: "UFO V03").displayName == "UFO V03")
        #expect(Equipment(kind: .brewer, brand: "UFO", model: "UFO").displayName == "UFO UFO")
        #expect(Equipment(kind: .brewer, brand: "Hario", model: "V60").displayName == "Hario V60")
    }

    @Test func aUFODoesNotTakeAV60Paper() {
        let ufo = Equipment(kind: .brewer, brand: "UFO", model: "V03")
        let paper = FilterStock(modelId: "hario-v60-white-jp-tabbed", size: "02", shape: .cone60)
        #expect(!FilterFit.compatible(paper, with: ufo))
    }
}

@MainActor
struct Lot8KitTests {
    @Test func adoptingTwiceKeepsOne() {
        let setup = Lot8.setup()
        let brewer = setup.adopt(Equipment(kind: .brewer, model: "V60", brewerType: "V60"), asDefaultIfFirstFor: .v60)
        setup.adopt(Equipment(kind: .brewer, model: "V60", brewerType: "V60"), asDefaultIfFirstFor: .v60)
        #expect(setup.equipment.count == 1)
        for _ in 0..<2 {
            setup.adopt(FilterStock(modelId: "cafec-abaca", size: "4cup"), defaultFor: brewer.id)
            setup.adopt(WaterProfile(name: "Tap", source: .tap))
        }
        #expect(setup.filterStock.count == 1)
        #expect(setup.waterProfiles.count == 1)
    }

    @Test func mergingKeepsTheOldestAndMovesTheBrews() {
        let setup = Lot8.setup()
        let first = Equipment(kind: .grinder, brand: "1Zpresso", model: "ZP6", createdAt: Date(timeIntervalSince1970: 1))
        var second = Equipment(kind: .grinder, brand: "1zpresso", model: "ZP6", createdAt: Date(timeIntervalSince1970: 2))
        second.isDefaultFor = [.v60]
        second.adjustment = .clicks
        setup.add(first)
        setup.add(second)
        #expect(setup.duplicateGroups.count == 1)
        let moved = setup.mergeDuplicates()
        #expect(setup.equipment.map(\.id) == [first.id])
        #expect(setup.equipment.first?.isDefaultFor == [.v60])
        #expect(setup.equipment.first?.adjustment == .clicks)
        var brew = Brew(method: .v60, dose: 15, water: 250, equipmentIDs: [second.id])
        brew.grind.grinderId = second.id
        let redirected = KitDuplicates.redirected(brew, moved)
        #expect(redirected?.equipmentIDs == [first.id])
        #expect(redirected?.grind.grinderId == first.id)
        #expect(KitDuplicates.redirected(Brew(method: .v60), moved) == nil)
    }

    @Test func theRecipesGrindReachesTheBrew() {
        let setup = Lot8.setup()
        let zp6 = Equipment(kind: .grinder, brand: "1Zpresso", model: "ZP6 Special", adjustment: .clicks)
        setup.add(zp6)
        var card = CoffeeCard(name: "Chelbesa")
        var last = Brew(method: .v60, dose: 15, water: 250)
        last.grind = GrindSetting(grinderId: zp6.id, value: 8)
        card.brews = [last]
        let recipe = RecipeGrind.setting(5, on: zp6, in: Recipe(name: "R", method: .v60, dose: 15, water: 150, steps: Lot8.steps))
        #expect(BrewPrefill.seed(card: card, recipe: recipe, setup: setup).grind.value == 5)
    }

    @Test func twoWatersOfOneNameAreNotTheSame() {
        let one = WaterProfile(name: "Home", source: .recipe, tds: 60)
        let two = WaterProfile(name: "Home", source: .recipe, tds: 90)
        #expect(KitDuplicates.waters([one, two]).isEmpty)
    }
}

struct Lot8KeyboardTests {
    /// Seen in the simulator: How much? declared the bar and showed none.
    /// A flow with its own header is hosted wherever it is presented.
    @Test func flowsWithoutANavigationStackHostTheBar() throws {
        var presented = 0
        for (path, text) in try BrewJourneySupport.appSources() {
            let flows = try text.matches(of: Regex(#"\b(BrewFlowHost|TastingFlow|NarrationCompareSheet)\("#)).count
            presented += flows
            #expect(text.components(separatedBy: ".hostsKeyboardBar()").count - 1 >= flows, "no host in \(path)")
        }
        #expect(presented >= 7)
    }

    /// A screen with its own navigation and a field on it carries the bar.
    /// The recipe page and the filter sheet had been missed.
    @Test func everyScreenWithAFieldHasTheBar() throws {
        let fields = try Regex(#"\b(TextField|TextRow|RollingCounter|TimeField|TagField|AIFeedbackScale|DictationField)\("#)
        for (path, text) in try BrewJourneySupport.appSources()
        where text.contains("NavigationStack {") && text.contains(fields) {
            #expect(text.contains("keyboardDoneButton()") || text.contains("KeyboardBar()") || text.contains("StepFlow("), "no keyboard bar in \(path)")
        }
    }

    @Test func theChainStopsAtItsEnds() {
        #expect(KeyboardChain.neighbour(of: 0, count: 3, .previous) == nil)
        #expect(KeyboardChain.neighbour(of: 0, count: 3, .next) == 1)
        #expect(KeyboardChain.neighbour(of: 2, count: 3, .next) == nil)
    }

    @Test func fieldsAreReadTopDownThenLeftToRight() {
        let left = CGRect(x: 0, y: 100, width: 50, height: 30)
        let right = CGRect(x: 100, y: 102, width: 50, height: 30)
        let below = CGRect(x: 0, y: 200, width: 50, height: 30)
        #expect(KeyboardChain.precedes(left, right))
        #expect(!KeyboardChain.precedes(right, left))
        #expect(KeyboardChain.precedes(right, below))
    }

    /// No number moves under a finger any more.
    @Test func theCounterHasNoDrag() throws {
        let text = try String(contentsOf: BrewJourneySupport.kohiRoot().appending(path: "Design/RollingCounter.swift"))
        #expect(!text.contains("DragGesture"))
    }
}

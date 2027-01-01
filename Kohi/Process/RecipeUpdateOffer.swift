import Foundation

/// After the pour: whether the recipe a brew came from should take what was
/// corrected on it. It is only ever offered, never written on its own.
///
/// The offer comes when this brew moved its steps or its amounts since it
/// opened, and the recipe does not already say the same. A Brew again opens
/// on the last brew's corrections, so declining once is not asked again
/// until something else changes.
nonisolated enum RecipeUpdateOffer {
    /// The amounts and the sequence, as compared: ids and rounding aside.
    struct Plan: Equatable, Sendable {
        var dose: Double?
        var liquid: Double?
        var steps: [Step]

        struct Step: Equatable, Sendable {
            var action: StepAction
            var at: Int
            var until: Int?
            var mass: Double?
            var note: String
            var agitation: Agitation?
            var accessories: Set<UUID>
            var valves: [ValveTurn]
        }

        init(dose: Double?, liquid: Double?, steps: [RecipeStep]) {
            self.dose = dose.map(Self.tenth)
            self.liquid = liquid.map(Self.tenth)
            self.steps = steps.filter { $0.action != .rinse }.map {
                Step(
                    action: $0.action,
                    at: $0.at,
                    until: $0.action.hasUntil ? $0.untilSeconds : nil,
                    mass: $0.action.acceptsMass ? $0.targetMass.map(Self.tenth) : nil,
                    note: $0.note.trimmingCharacters(in: .whitespacesAndNewlines),
                    agitation: $0.agitation,
                    accessories: Set($0.accessoryIDs),
                    valves: $0.valves ?? []
                )
            }
        }

        /// The brew's amounts and the plan it carries.
        init(brew: Brew) {
            self.init(
                dose: brew.dose,
                liquid: RecipeScaling.liquid(of: brew),
                steps: brew.recipeSnapshot?.steps ?? []
            )
        }

        init(recipe: Recipe) {
            self.init(dose: recipe.dose, liquid: RecipeScaling.liquid(of: recipe), steps: recipe.steps)
        }

        private static func tenth(_ value: Double) -> Double { (value * 10).rounded() / 10 }
    }

    /// The recipe as it would be saved, or nil when there is nothing to
    /// offer: no recipe of yours behind the brew, nothing corrected since
    /// the brew opened, or the recipe already the same.
    static func proposal(for brew: Brew, opening: Plan?, stored: Recipe?) -> Recipe? {
        guard let stored, stored.source == .mine || stored.source == .express,
              let opening, brew.recipeSnapshot != nil
        else { return nil }
        let now = Plan(brew: brew)
        guard now != opening, now != Plan(recipe: stored) else { return nil }
        return updating(stored, from: brew)
    }

    /// The recipe with the brew's amounts and sequence. Its name, its place
    /// and a rinse of its own stay as they were.
    static func updating(_ recipe: Recipe, from brew: Brew) -> Recipe {
        var next = recipe
        next.dose = brew.dose
        if recipe.method == .espresso {
            next.beverage = brew.beverage
        } else {
            next.water = brew.water
        }
        let steps = (brew.recipeSnapshot?.steps ?? []).filter { $0.action != .rinse }
        next.steps = PourSplit.inTimeOrder(recipe.steps.filter { $0.action == .rinse } + steps)
        return next.timedBySteps()
    }
}

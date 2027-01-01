import Foundation

/// The sequence a brew's Steps editor opens on, and what Save writes back.
///
/// A brew carries two sequences: the plan it was brewed from, as the recipe
/// snapshot, at the day's amounts and with each step's notes and
/// accessories; and what was done, as steps recorded by the timer, the
/// dictation or an edit. The editor opens on what was done when something
/// was, and on the plan otherwise. Brew again records nothing, so it opens
/// on the plan it took from the last brew, not on a copy of that brew's
/// steps with every start put back to 0:00.
nonisolated enum BrewStepsDraft {
    static func recipe(for brew: Brew, card: CoffeeCard, fallbackName: String) -> Recipe {
        var recipe = RecipeRules.recipe(from: brew, card: card, source: .express, name: brew.recipeName)
        recipe.steps = steps(for: brew)
        if recipe.name.isEmpty { recipe.name = fallbackName }
        return recipe
    }

    static func steps(for brew: Brew) -> [RecipeStep] {
        let plan = brew.recipeSnapshot.map { $0.steps.filter { $0.action != .rinse } } ?? []
        let done = recorded(brew)
        let steps: [RecipeStep]
        if (brew.actualSteps.isEmpty || brew.actualSource == .none), !plan.isEmpty {
            steps = plan
        } else if brew.actualSource == .edited, follows(plan, done) {
            // Save wrote the edited sequence onto the snapshot too, with
            // what a brew step has no room for: each end, each accessory.
            steps = plan
        } else if !done.isEmpty {
            steps = carryingAccessories(from: plan, into: done)
        } else {
            steps = brew.plannedSteps.map {
                RecipeStep(
                    id: $0.id,
                    at: $0.at,
                    action: $0.action,
                    targetMass: $0.mass ?? $0.targetMass,
                    untilSeconds: $0.targetAt,
                    note: $0.note,
                    agitation: $0.agitation,
                    valves: $0.valves
                )
            }
        }
        return chained(steps)
    }

    /// The rows It's done lists under As brewed. Until something is
    /// recorded they are the plan, at its own times: the plan kept on the
    /// brew has every start at 0:00, which is how each row read 0:00.
    static func shown(for brew: Brew) -> [BrewStep] {
        guard brew.actualSteps.isEmpty || brew.actualSource == .none else { return brew.actualSteps }
        return steps(for: brew).enumerated().map { index, step in
            BrewStep(
                id: step.id,
                index: index,
                action: step.action,
                at: step.at,
                targetMass: step.targetMass,
                note: step.note,
                agitation: step.agitation,
                valves: step.valves
            )
        }
    }

    /// Times that are missing are given by the step before, never made up:
    /// a step that starts at 0:00 after the first one, or before the one it
    /// follows, starts where that one ends. An end at or before its own
    /// start is no end, and is left empty to fill rather than read 0:00–0:00.
    static func chained(_ steps: [RecipeStep]) -> [RecipeStep] {
        var out = steps
        for index in out.indices {
            if index > 0 {
                let previous = out[index - 1]
                if out[index].at == 0 || out[index].at < previous.at {
                    out[index].at = previous.untilSeconds ?? previous.at
                }
            }
            if let until = out[index].untilSeconds, until <= out[index].at {
                out[index].untilSeconds = nil
            }
        }
        return out
    }

    /// What the Steps editor saved becomes what was done on this brew, and
    /// the plan it carries: the next Brew again takes it from there, ends
    /// and accessories included. The dose and water written there are the
    /// brew's too.
    static func apply(_ recipe: Recipe, to brew: inout Brew) {
        let steps = recipe.steps.filter { $0.action != .rinse }
        brew.actualSteps = steps.enumerated().map { index, step in
            BrewStep(
                index: index,
                action: step.action,
                at: step.at,
                mass: step.targetMass,
                targetAt: step.at,
                targetMass: step.targetMass,
                note: step.note,
                agitation: step.agitation,
                valves: step.valves
            )
        }
        brew.recipeName = recipe.name
        brew.actualSource = .edited
        if let dose = recipe.dose { brew.dose = dose }
        if brew.method == .espresso {
            if let beverage = recipe.beverage { brew.beverage = beverage }
        } else if let water = recipe.water {
            brew.water = water
        }
        var plan = recipe
        plan.steps = steps
        var snapshot = RecipeSnapshot(from: plan)
        if let previous = brew.recipeSnapshot {
            snapshot.source = previous.source
            snapshot.attribution = previous.attribution
            snapshot.referenceID = previous.referenceID
            snapshot.temperature = previous.temperature
            snapshot.seconds = StepEditing.total(of: steps, typed: previous.seconds)
            snapshot.grindLabel = previous.grindLabel
            snapshot.grind = previous.grind
            snapshot.brewerType = previous.brewerType
        }
        brew.recipeSnapshot = snapshot
        brew.refreshPourRates()
    }

    /// The steps that were done, as a sequence to edit.
    private static func recorded(_ brew: Brew) -> [RecipeStep] {
        brew.actualSteps
            .filter { !$0.skipped && $0.action != .rinse }
            .map { step in
                RecipeStep(
                    at: step.began,
                    action: step.action,
                    targetMass: step.mass ?? step.targetMass,
                    // The timer knows both ends of a step it recorded.
                    untilSeconds: step.startedAt == nil ? step.targetAt : step.at,
                    note: step.note,
                    agitation: step.agitation,
                    valves: step.valves
                )
            }
    }

    /// The plan is the same sequence as what was done: same steps, same starts.
    private static func follows(_ plan: [RecipeStep], _ done: [RecipeStep]) -> Bool {
        plan.count == done.count && !plan.isEmpty
            && zip(plan, done).allSatisfy { $0.action == $1.action && $0.at == $1.at }
    }

    /// A brew step has no room for accessories: they come from the plan,
    /// step for step, when the two are the same sequence of actions.
    private static func carryingAccessories(from plan: [RecipeStep], into done: [RecipeStep]) -> [RecipeStep] {
        guard plan.count == done.count,
              zip(plan, done).allSatisfy({ $0.action == $1.action })
        else { return done }
        return zip(plan, done).map { planned, step in
            var step = step
            if step.accessoryIDs.isEmpty { step.accessoryIDs = planned.accessoryIDs }
            return step
        }
    }
}

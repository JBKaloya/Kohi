import Foundation

/// Edits on the step list that keep its times and its masses in step with
/// each other.
///
/// The list is a timeline: a step that gets longer pushes the ones after it,
/// and they keep their durations. Masses are stored as the scale reads them,
/// cumulative, so a pour that changes moves every mass after it too.
nonisolated enum StepEditing {
    /// What a step lasts when nothing around it says how long.
    static let defaultDuration = 15

    // MARK: - Reading

    /// When a step ends: its own end, else where the next one starts, else
    /// the total when it is later than the start.
    static func end(of index: Int, in steps: [RecipeStep], total: Int? = nil) -> Int {
        let step = steps[index]
        if let until = step.untilSeconds, until > step.at { return until }
        if index + 1 < steps.count { return max(steps[index + 1].at, step.at) }
        return max(total ?? step.at, step.at)
    }

    /// How long the recipe runs: the end of its last step. A recipe without
    /// steps has only the time that was typed.
    static func total(of steps: [RecipeStep], typed seconds: Int?) -> Int? {
        let run = PourSplit.inTimeOrder(steps.filter { $0.action != .rinse })
        guard !run.isEmpty else { return seconds }
        // The last to end, which a step lying inside another is not.
        let latest = run.indices.map { end(of: $0, in: run, total: seconds) }.max() ?? 0
        return latest > 0 ? latest : seconds
    }

    /// Water each step adds, or nil when it carries none.
    static func added(_ steps: [RecipeStep]) -> [Double?] {
        var reached = 0.0
        return steps.map { step in
            guard step.action != .rinse, let mass = step.targetMass else { return nil }
            defer { reached = max(reached, mass) }
            return max(mass - reached, 0)
        }
    }

    static func reached(_ steps: [RecipeStep]) -> Double {
        added(steps).compactMap { $0 }.reduce(0, +)
    }

    /// What is still to pour, given the water of the recipe.
    static func remaining(_ steps: [RecipeStep], water: Double?) -> Double {
        guard let water else { return 0 }
        return max(water - reached(steps), 0)
    }

    // MARK: - Adding

    /// A step between two others. It starts where the one before ends. A gap
    /// there is filled exactly; without one the step lasts 15 s and the rest
    /// moves by as much. A pour brings the water still to pour.
    static func inserting(
        _ action: StepAction,
        after index: Int,
        in steps: [RecipeStep],
        water: Double? = nil
    ) -> [RecipeStep] {
        guard steps.indices.contains(index) else { return steps }
        let previous = steps[index]
        let at = max(previous.untilSeconds ?? previous.at, previous.at)
        var next = steps
        var until: Int?
        if action.hasUntil {
            if index + 1 < steps.count, steps[index + 1].at > at {
                until = steps[index + 1].at
            } else {
                until = at + defaultDuration
                next = shifting(next, from: index + 1, by: defaultDuration)
            }
        }
        var masses = added(next)
        let mass: Double? = action.acceptsMass ? remaining(steps, water: water) : nil
        next.insert(RecipeStep(at: at, action: action, targetMass: mass, untilSeconds: until), at: index + 1)
        masses.insert(mass, at: index + 1)
        return cumulating(masses, in: next)
    }

    /// A step at the end. Water never lands after the drawdown: it goes
    /// before it, and the drawdown moves.
    static func appending(_ action: StepAction, to steps: [RecipeStep], water: Double? = nil) -> [RecipeStep] {
        guard let last = steps.last else {
            return [RecipeStep(
                at: 0,
                action: action,
                targetMass: action.acceptsMass ? (water ?? 0) : nil,
                untilSeconds: action.hasUntil ? defaultDuration : nil
            )]
        }
        if action.acceptsMass, isDrawdown(last), steps.count > 1 {
            return inserting(action, after: steps.count - 2, in: steps, water: water)
        }
        return inserting(action, after: steps.count - 1, in: steps, water: water)
    }

    /// Sequences written before the drawdown was a step of its own carry it
    /// as a wait with that note.
    static func isDrawdown(_ step: RecipeStep) -> Bool {
        step.action == .drawdown || (step.action == .wait && step.note == "Drawdown")
    }

    // MARK: - Times

    /// A step's end moved. Everything after it moves by as much and keeps
    /// its duration. An end at or before its own start is refused.
    static func settingUntil(_ until: Int?, at index: Int, in steps: [RecipeStep]) -> [RecipeStep] {
        guard steps.indices.contains(index) else { return steps }
        var next = steps
        guard let until else {
            next[index].untilSeconds = nil
            return next
        }
        guard until > steps[index].at else { return steps }
        let delta: Int
        if let old = steps[index].untilSeconds, old > steps[index].at {
            delta = until - old
        } else if index + 1 < steps.count {
            // It had no end: only what it now covers has to move.
            delta = max(until - steps[index + 1].at, 0)
        } else {
            delta = 0
        }
        next[index].untilSeconds = until
        return shifting(next, from: index + 1, by: delta)
    }

    /// A step's start moved: it keeps its duration, and so does all that
    /// follows. The step before stretches or shrinks when the two touched.
    static func settingStart(_ at: Int, at index: Int, in steps: [RecipeStep]) -> [RecipeStep] {
        guard steps.indices.contains(index), at >= 0, at != steps[index].at else { return steps }
        let delta = at - steps[index].at
        guard index > 0 else { return shifting(steps, from: 0, by: delta) }
        let before = steps[index - 1]
        var next = steps
        if let end = before.untilSeconds, end > before.at {
            if end == steps[index].at {
                guard at > before.at else { return steps }
                next[index - 1].untilSeconds = at
            } else if at < end {
                return steps
            }
        } else if at < before.at {
            return steps
        }
        return shifting(next, from: index, by: delta)
    }

    static func shifting(_ steps: [RecipeStep], from index: Int, by delta: Int) -> [RecipeStep] {
        guard delta != 0, index < steps.count else { return steps }
        var next = steps
        for position in max(index, 0)..<next.count {
            next[position].at = max(next[position].at + delta, 0)
            next[position].untilSeconds = next[position].untilSeconds.map { max($0 + delta, 0) }
        }
        return next
    }

    // MARK: - Masses

    /// The grams one step pours. Every mass after it moves with it.
    static func settingAdded(_ grams: Double, at index: Int, in steps: [RecipeStep]) -> [RecipeStep] {
        guard steps.indices.contains(index) else { return steps }
        var masses = added(steps)
        masses[index] = max(grams, 0)
        return cumulating(masses, in: steps)
    }

    private static func cumulating(_ masses: [Double?], in steps: [RecipeStep]) -> [RecipeStep] {
        var reached = 0.0
        return zip(steps, masses).map { step, grams in
            guard let grams else { return step }
            var next = step
            reached += grams
            next.targetMass = reached
            return next
        }
    }

    // MARK: - Order

    /// Two neighbours swapped. Each keeps its duration and its grams; the
    /// times and the masses are read again in the new order.
    static func swapping(_ index: Int, in steps: [RecipeStep]) -> [RecipeStep] {
        guard steps.indices.contains(index), steps.indices.contains(index + 1) else { return steps }
        var masses = added(steps)
        var next = steps
        let first = steps[index]
        let second = steps[index + 1]
        let firstEnd = max(first.untilSeconds ?? first.at, first.at)
        let gap = max(second.at - firstEnd, 0)
        next[index] = moved(second, to: first.at)
        let newEnd = next[index].untilSeconds ?? next[index].at
        next[index + 1] = moved(first, to: newEnd + gap)
        masses.swapAt(index, index + 1)
        return cumulating(masses, in: next)
    }

    /// A step taken out. The others keep their grams, and the time it took
    /// stays free: a step inserted there fills it.
    static func removing(at index: Int, from steps: [RecipeStep]) -> [RecipeStep] {
        guard steps.indices.contains(index) else { return steps }
        var masses = added(steps)
        var next = steps
        next.remove(at: index)
        masses.remove(at: index)
        return cumulating(masses, in: next)
    }

    /// A step that becomes another. It gives up the water or the end the
    /// new action has no use for, and is given the ones it needs.
    static func settingAction(
        _ action: StepAction,
        at index: Int,
        in steps: [RecipeStep],
        water: Double? = nil
    ) -> [RecipeStep] {
        guard steps.indices.contains(index), steps[index].action != action else { return steps }
        var masses = added(steps)
        var next = steps
        if !action.acceptsMass {
            next[index].targetMass = nil
            masses[index] = nil
        } else if masses[index] == nil, action != .steep {
            masses[index] = remaining(steps, water: water)
        }
        next[index].action = action
        next[index].derived = false
        if !action.hasUntil {
            next[index].untilSeconds = nil
        } else if next[index].untilSeconds == nil {
            let at = next[index].at
            if index + 1 < next.count, next[index + 1].at > at {
                next[index].untilSeconds = next[index + 1].at
            } else {
                next[index].untilSeconds = at + defaultDuration
                next = shifting(next, from: index + 1, by: defaultDuration)
            }
        }
        return cumulating(masses, in: next)
    }

    private static func moved(_ step: RecipeStep, to at: Int) -> RecipeStep {
        var next = step
        next.at = at
        next.untilSeconds = step.untilSeconds.map { at + max($0 - step.at, 0) }
        return next
    }
}

nonisolated extension Recipe {
    /// The one duration every screen shows: the end of the last step, or the
    /// typed time when there are no steps.
    var totalSeconds: Int? { StepEditing.total(of: steps, typed: seconds) }

    /// The recipe as it is kept: its time is what its steps add up to.
    func timedBySteps() -> Recipe {
        var next = self
        next.seconds = totalSeconds
        return next
    }
}

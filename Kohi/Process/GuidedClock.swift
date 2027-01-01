import Foundation

/// The timer's reading of the plan: which step is on, what comes next, and
/// what to announce. Pure, so a brew left alone can be replayed in a test.
nonisolated enum GuidedClock {
    /// One step passed by the clock, at the moment the plan gave it.
    struct Passage: Equatable, Sendable {
        let index: Int
        let at: Int
        /// When the step after it starts: later, when the plan leaves a gap.
        let next: Int
    }

    static func end(of index: Int, in steps: [RecipeStep], total: Int?) -> Double {
        GuidedTarget.targetTime(for: steps, at: index, total: total)
    }

    /// When the step after takes over. A pour written until 0:20 with the
    /// next at 0:30 leaves ten seconds to wait: the next one is not early.
    static func handover(after index: Int, in steps: [RecipeStep], total: Int?) -> Double {
        let end = end(of: index, in: steps, total: total)
        guard index + 1 < steps.count else { return end }
        return max(end, Double(steps[index + 1].at))
    }

    /// Between a step that is over and one that has not started.
    static func isBetween(after index: Int, in steps: [RecipeStep], elapsed: Double, total: Int?) -> Bool {
        guard steps.indices.contains(index) else { return false }
        return elapsed >= end(of: index, in: steps, total: total)
            && elapsed < handover(after: index, in: steps, total: total)
    }

    /// The steps the clock has gone past. Each ends at its own time, however
    /// late the tick that sees it: a phone locked for a minute catches up on
    /// two steps at once, and both keep their time. A step gone back to is
    /// `held`: it waits for a tap.
    static func passages(
        from index: Int,
        elapsed: Double,
        steps: [RecipeStep],
        total: Int?,
        held: Int? = nil
    ) -> [Passage] {
        var out: [Passage] = []
        var current = index
        while current < steps.count, current != held {
            let next = handover(after: current, in: steps, total: total)
            guard elapsed >= next else { break }
            out.append(Passage(index: current, at: Int(end(of: current, in: steps, total: total)), next: Int(next)))
            current += 1
        }
        return out
    }

    /// The next thing to do: a step, or the valve when it turns first.
    enum Next: Equatable, Sendable {
        case step(index: Int, at: Int)
        case valve(ValveState, at: Int)
        case end(at: Int)

        var at: Int {
            switch self {
            case .step(_, let at), .valve(_, let at), .end(let at): at
            }
        }
    }

    static func next(steps: [RecipeStep], index: Int, elapsed: Double, total: Int?) -> Next? {
        guard steps.indices.contains(index) else { return nil }
        let end = Int(handover(after: index, in: steps, total: total))
        if let turn = ValveTimeline.next(in: steps, after: elapsed), turn.at < end || index == steps.count - 1 && turn.at <= end {
            return .valve(turn.state, at: turn.at)
        }
        return index + 1 < steps.count ? .step(index: index + 1, at: end) : .end(at: end)
    }

    /// "Next: Pour 1 · 80 g at 0:45".
    static func line(_ next: Next, steps: [RecipeStep]) -> String {
        let time = TimeText.string(next.at)
        switch next {
        case .valve(let state, _): return "Next: \(state.instruction) at \(time)"
        case .end: return "Ends at \(time)"
        case .step(let index, _):
            var what = StepsSummary.title(StepNaming.titles(for: steps)[index], grams: StepEditing.added(steps)[index])
            // A turn that comes with the step is said with it.
            if let turn = ValveTimeline.events(in: steps).first(where: { $0.at == next.at && $0.at > 0 }) {
                what += ", \(turn.state.instruction.lowercased())"
            }
            return "Next: \(what) at \(time)"
        }
    }

    /// 5, 4, 3, 2, 1 before the next change; nil the rest of the time.
    static func countdown(to next: Next?, elapsed: Double) -> Int? {
        guard let next else { return nil }
        let left = Double(next.at) - elapsed
        guard left > 0, left <= 5 else { return nil }
        return Int(left.rounded(.up))
    }

    /// What one tick has to sound: a warning three seconds before a change,
    /// and the change itself.
    enum Cue: Equatable, Sendable { case soon, change }

    static func cue(from before: Double, to now: Double, changes: [Int]) -> Cue? {
        let crossed = { (moment: Double) in before < moment && now >= moment }
        if changes.contains(where: { crossed(Double($0)) }) { return .change }
        // Not on a step too short to have warned about.
        if changes.contains(where: { $0 > 3 && crossed(Double($0) - 3) }) { return .soon }
        return nil
    }

    /// Every moment something changes, in order.
    static func changes(steps: [RecipeStep], total: Int?) -> [Int] {
        let ends = steps.indices.flatMap {
            [Int(end(of: $0, in: steps, total: total)), Int(handover(after: $0, in: steps, total: total))]
        }
        return Set(ends + ValveTimeline.turns(in: steps).map(\.at)).filter { $0 > 0 }.sorted()
    }
}

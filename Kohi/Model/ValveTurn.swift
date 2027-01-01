import Foundation

/// The valve of a Switch, a Clever or another dripper that can hold its
/// water. Closed it steeps, open it drains.
nonisolated enum ValveState: String, Codable, CaseIterable, Identifiable, Sendable {
    case open
    case closed

    var id: String { rawValue }
    var label: String { self == .open ? "Valve open" : "Valve closed" }
    /// What to do to get there.
    var instruction: String { self == .open ? "Open valve" : "Close valve" }
    var other: ValveState { self == .open ? .closed : .open }
}

/// One turn of the valve inside a step. Its moment is counted from the start
/// of the step, so a step that moves or a sequence that shifts takes the
/// valve along.
nonisolated struct ValveTurn: Codable, Hashable, Sendable, Identifiable {
    var state: ValveState
    var after: Int

    var id: String { "\(state.rawValue)-\(after)" }

    init(_ state: ValveState, after: Int) {
        self.state = state
        self.after = max(after, 0)
    }
}

/// The valve read along the whole sequence.
nonisolated enum ValveTimeline {
    struct Event: Equatable, Sendable {
        let state: ValveState
        let at: Int
        let stepIndex: Int
    }

    static func events(in steps: [RecipeStep]) -> [Event] {
        steps.enumerated().flatMap { index, step in
            (step.valves ?? []).map { Event(state: $0.state, at: step.at + $0.after, stepIndex: index) }
        }
        .enumerated()
        .sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }
        .map(\.element)
    }

    /// How the valve stands before the clock starts. A turn at 0:00 says it;
    /// otherwise it is the opposite of the first turn. Nil without a valve.
    static func start(of steps: [RecipeStep]) -> ValveState? {
        guard let first = events(in: steps).first else { return nil }
        return first.at == 0 ? first.state : first.state.other
    }

    static func state(of steps: [RecipeStep], at elapsed: Double) -> ValveState? {
        guard let start = start(of: steps) else { return nil }
        return events(in: steps).last { Double($0.at) <= elapsed }?.state ?? start
    }

    static func next(in steps: [RecipeStep], after elapsed: Double) -> Event? {
        events(in: steps).first { Double($0.at) > elapsed }
    }

    /// The state before a given moment of a step, to offer the other one.
    static func proposal(for index: Int, in steps: [RecipeStep]) -> ValveTurn {
        let step = steps[index]
        let end = StepEditing.end(of: index, in: steps)
        let before = events(in: steps).last { $0.stepIndex <= index }?.state
        // The first turn of a sequence opens a valve that was closed.
        return ValveTurn(before?.other ?? .open, after: end <= step.at ? 0 : (end - step.at) / 2)
    }

    /// Written so the valve starts as asked: a turn at 0:00 on the first step.
    static func starting(_ state: ValveState?, in steps: [RecipeStep]) -> [RecipeStep] {
        guard !steps.isEmpty else { return steps }
        var next = steps
        var turns = (next[0].valves ?? []).filter { next[0].at + $0.after > 0 }
        if let state { turns.insert(ValveTurn(state, after: 0), at: 0) }
        next[0].valves = turns.isEmpty ? nil : turns
        return next
    }

    /// One more turn, in the middle of the step, the other way round.
    static func adding(to index: Int, in steps: [RecipeStep]) -> [RecipeStep] {
        guard steps.indices.contains(index) else { return steps }
        var next = steps
        let turn = proposal(for: index, in: steps)
        var turns = next[index].valves ?? []
        guard !turns.contains(turn) else { return steps }
        turns.append(turn)
        next[index].valves = turns.sorted { $0.after < $1.after }
        return next
    }

    static func replacing(_ turn: ValveTurn, with new: ValveTurn?, at index: Int, in steps: [RecipeStep]) -> [RecipeStep] {
        guard steps.indices.contains(index), var turns = steps[index].valves,
              let position = turns.firstIndex(of: turn)
        else { return steps }
        var next = steps
        turns.remove(at: position)
        if let new, !turns.contains(new) { turns.append(new) }
        turns.sort { $0.after < $1.after }
        next[index].valves = turns.isEmpty ? nil : turns
        return next
    }

    /// A turn given another time. It goes to the step that is on at that
    /// moment, so 0:30 can be typed from anywhere.
    static func moving(_ turn: ValveTurn, of index: Int, to time: Int, in steps: [RecipeStep]) -> [RecipeStep] {
        guard steps.indices.contains(index), time >= 0 else { return steps }
        var next = replacing(turn, with: nil, at: index, in: steps)
        let target = next.lastIndex { $0.at <= time } ?? 0
        let moved = ValveTurn(turn.state, after: time - next[target].at)
        var turns = next[target].valves ?? []
        if !turns.contains(moved) { turns.append(moved) }
        next[target].valves = turns.sorted { $0.after < $1.after }
        return next
    }

    /// The turns after the start, which are what the timer announces.
    static func turns(in steps: [RecipeStep]) -> [Event] {
        events(in: steps).filter { $0.at > 0 }
    }
}

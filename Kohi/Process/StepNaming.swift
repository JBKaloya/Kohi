import Foundation

/// What a step is called, the same in the editor, on the timer and in It's
/// done. The bloom is the bloom; the pours after it are counted. Waits and
/// gestures have a name and no number.
nonisolated enum StepNaming {
    static func titles(_ actions: [StepAction]) -> [String] {
        let pours = actions.count { $0 == .pour }
        var rank = 0
        return actions.map { action in
            guard action == .pour, pours > 1 else { return action.label }
            rank += 1
            return "\(action.label) \(rank)"
        }
    }

    static func titles(for steps: [RecipeStep]) -> [String] {
        zip(steps, titles(steps.map(\.action))).map { step, title in
            named(step.action, note: step.note) ?? title
        }
    }

    static func titles(for steps: [BrewStep]) -> [String] {
        zip(steps, titles(steps.map(\.action))).map { step, title in
            named(step.action, note: step.note) ?? title
        }
    }

    /// The number a pour carries, for a badge. Nil on everything else.
    static func pourNumber(at index: Int, in steps: [RecipeStep]) -> Int? {
        guard steps.indices.contains(index), steps[index].action == .pour else { return nil }
        return steps.prefix(index + 1).count { $0.action == .pour }
    }

    /// A step of your own is called what you wrote.
    private static func named(_ action: StepAction, note: String) -> String? {
        guard action == .custom else { return nil }
        let name = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }
}

nonisolated extension StepAction {
    /// For a badge where a pour has its number.
    var symbol: String {
        switch self {
        case .bloom: "drop"
        case .pour, .fill, .shot: "drop.fill"
        case .stir: "arrow.triangle.2.circlepath"
        case .swirl: "tornado"
        case .press: "arrow.down.to.line"
        case .drawdown: "arrow.down"
        case .steep: "timer"
        case .release: "lock.open"
        case .wait: "hourglass"
        case .rinse: "shower"
        case .preInfusion: "drop"
        case .custom: "circle.fill"
        }
    }
}

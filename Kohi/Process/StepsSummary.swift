import Foundation

/// The sequence in a few lines: "5 steps · 2:00", then what happens when.
nonisolated enum StepsSummary {
    struct Line: Identifiable, Equatable, Sendable {
        let id: String
        let time: String
        let title: String
        let grams: String?
    }

    static func headline(_ recipe: Recipe) -> String {
        let count = recipe.steps.count
        let steps = count == 1 ? "1 step" : "\(count) steps"
        return [steps, recipe.timeLabel].compactMap { $0 }.joined(separator: " · ")
    }

    static func title(_ name: String, grams: Double?) -> String {
        guard let grams, grams > 0 else { return name }
        return "\(name) · \(GrindRange.number(grams)) g"
    }

    static func lines(_ recipe: Recipe) -> [Line] {
        let names = StepNaming.titles(for: recipe.steps)
        let poured = StepEditing.added(recipe.steps)
        return recipe.steps.indices.flatMap { index -> [Line] in
            let step = recipe.steps[index]
            let own = Line(
                id: step.id.uuidString,
                time: TimeText.string(step.at),
                title: names[index],
                grams: poured[index].flatMap { $0 > 0 ? "\(GrindRange.number($0)) g" : nil }
            )
            let turns = (step.valves ?? []).map { turn in
                Line(
                    id: "\(step.id.uuidString)-\(turn.id)",
                    time: TimeText.string(step.at + turn.after),
                    title: turn.state.label,
                    grams: nil
                )
            }
            return [own] + turns
        }
    }
}

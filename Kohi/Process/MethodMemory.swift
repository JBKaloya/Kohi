import Foundation

/// What a draft was under each dripper it has been, while the editor is open.
///
/// Going to espresso and back gives the recipe back as it was, steps
/// included. Between two filter drippers the dose and the water are kept.
nonisolated struct MethodMemory: Equatable, Sendable {
    private var kept: [BrewerType: Recipe] = [:]
    /// The filter recipe left behind when the draft became an espresso.
    private var lastFilter: BrewerType?

    mutating func switching(_ draft: Recipe, to type: BrewerType) -> Recipe {
        let from = draft.brewerKind
        guard from != type else { return draft }
        kept[from] = draft
        if from != .espresso { lastFilter = from }

        var next: Recipe
        if from == .espresso || type == .espresso {
            next = crossing(draft, to: type)
        } else {
            next = draft
            if let before = kept[type], before.dose == draft.dose, before.water == draft.water {
                next.steps = before.steps
                next.seconds = before.seconds
            } else if draft.steps.allSatisfy(\.derived) {
                next = Self.fresh(next, as: type)
            }
        }
        // The words written on the recipe follow it whatever it is brewed in.
        next.name = draft.name
        next.method = type.method
        next.brewerType = type
        return next
    }

    /// Between a filter and an espresso nothing carries over but the dose.
    private func crossing(_ draft: Recipe, to type: BrewerType) -> Recipe {
        let same = kept[type]
        let base = same ?? (type == .espresso ? nil : lastFilter.flatMap { kept[$0] })
        guard let base else {
            var next = draft
            next.steps = []
            next.water = type == .espresso ? nil : (draft.dose ?? RecipeCreation.blankDose) * RecipeCreation.blankRatio
            next.beverage = type == .espresso ? (draft.dose ?? RecipeCreation.blankDose) * 2 : nil
            return Self.fresh(next, as: type)
        }
        var next = base
        if let dose = draft.dose, dose != base.dose {
            next = PourSplitEditing.settingDose(dose, on: base, countsBloom: base.splitCountsBloom ?? true)
        }
        if same == nil, next.steps.allSatisfy(\.derived) { next = Self.fresh(next, as: type) }
        return next
    }

    private static func fresh(_ recipe: Recipe, as type: BrewerType) -> Recipe {
        var next = recipe
        next.method = type.method
        next.brewerType = type
        next.steps = []
        next.seconds = nil
        return DefaultSequence.filling(next, type: type).timedBySteps()
    }
}

nonisolated extension Recipe {
    /// The dripper the recipe is written for, or the one its method implies.
    var brewerKind: BrewerType {
        guard let brewerType, brewerType.method == method else { return DefaultSequence.type(for: method) }
        return brewerType
    }
}

/// The first question of a new recipe. The method follows from the dripper.
nonisolated enum RecipeFamily: String, CaseIterable, Identifiable, Sendable {
    case pourOver, espresso, batch, other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pourOver: "Pour over"
        case .espresso: "Espresso"
        case .batch: "Batch"
        case .other: "Other"
        }
    }

    var types: [BrewerType] {
        switch self {
        case .pourOver: [.v60, .flat, .chemex, .immersionSwitch]
        case .espresso: [.espresso]
        case .batch: [.batch]
        case .other: [.aeropress, .frenchPress, .moka, .coldBrew]
        }
    }

    init(_ type: BrewerType) {
        self = Self.allCases.first { $0.types.contains(type) } ?? .other
    }

    /// The drippers of the kit first, each group in its own order.
    func types(owned: Set<BrewerType>) -> [BrewerType] {
        types.filter(owned.contains) + types.filter { !owned.contains($0) }
    }
}

nonisolated extension BrewerType {
    /// On a recipe. "Immersion" is what the kit stores for the valve drippers.
    var recipeLabel: String {
        switch self {
        case .v60: "Cone"
        case .flat: "Flat"
        case .immersionSwitch: "Valve"
        default: label
        }
    }
}

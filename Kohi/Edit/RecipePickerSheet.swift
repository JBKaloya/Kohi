import SwiftUI

/// The Recipe row's list: what the card printed, what the rules suggest, the
/// reference recipes, your last brew, and your own saved ones.
///
/// Grouped by provenance rather than merged into one ranked list, because
/// picking a recipe is a choice about whose judgement to follow. Lives without
/// a NavigationStack so the brew flow can embed it.
struct RecipePickerList: View {
    enum Lane: String, CaseIterable, Identifiable {
        case mine
        case pros

        var id: String { rawValue }

        var label: String {
            switch self {
            case .mine: "Mine"
            case .pros: Copy.fromThePros
            }
        }
    }

    let card: CoffeeCard
    let method: BrewMethod?
    /// The journey's tab, when it knows more than the method: a batch brew
    /// records `.filter` like a flat dripper.
    var family: BrewerFamily? = nil
    /// When set, rows show the recipe at this cup size and keep a "scaled from"
    /// line rather than hiding a 15 g recipe from a 30 g brew.
    var size: RecipeSize? = nil
    var selected: Recipe? = nil
    var lane: Lane? = nil
    /// New recipe, first in Mine. Shown even when Mine is empty.
    var onCreate: (() -> Void)? = nil
    let onPick: (Recipe) -> Void

    @Environment(CardStore.self) private var store
    @Environment(RecipeStore.self) private var recipes

    var body: some View {
        VStack(alignment: .leading, spacing: 30) {
            if shows(.mine), !recipes.recipes.isEmpty || onCreate != nil {
                section(.mine, recipes: filtered(recipes.recipes).sorted { $0.createdAt > $1.createdAt }, onCreate: onCreate)
            }
            if shows(.pros) {
                section(.pros, recipes: dedupedReferences)
            }
        }
    }

    private func shows(_ wanted: Lane) -> Bool {
        lane == nil || lane == wanted
    }

    // MARK: - Sources

    private var suggested: RecipeSuggestion? {
        let result = RecipeRules.suggestion(
            for: card,
            method: method,
            mine: recipes.recipes,
            neighbours: store.cards
        )
        guard let result, result.provenance != .card else { return nil }
        return result
    }

    /// Filtered by family (Hand brew / Batch brew / Espresso / Cold brew), not
    /// the exact method. A Chemex or an AeroPress is still a candidate after a
    /// V60, and Moka sits with Espresso.
    private func filtered(_ pool: [Recipe]) -> [Recipe] {
        if let family {
            return pool.filter { RecipePickerMatch.belongs($0, to: family) }
        }
        guard let method else { return pool }
        return pool.filter { RecipePickerMatch.belongs($0, to: method) }
    }

    /// A recipe already offered as Suggested is not listed again under From
    /// the pros. Capture 3 showed Ultimate twice.
    private var dedupedReferences: [Recipe] {
        RecipePickerMatch.withoutDuplicate(
            filtered(ReferenceBase.recipes),
            of: suggested?.recipe
        )
    }

    @ViewBuilder
    private func section(_ group: Lane, recipes list: [Recipe], onCreate: (() -> Void)? = nil) -> some View {
        if !list.isEmpty || onCreate != nil {
            VStack(alignment: .leading, spacing: 12) {
                // Under a tab the tab already names the group.
                if lane == nil {
                    Text(group.label).catalogueLabel()
                    Rectangle().fill(Palette.hairline).frame(height: 1)
                }

                if let onCreate {
                    NewRecipeRow(action: onCreate)
                }

                VStack(spacing: 0) {
                    ForEach(list) { recipe in
                        let shown = displayed(recipe)
                        RecipeRowView(
                            recipe: shown.recipe,
                            provenance: RecipeRowView.provenance(of: recipe, under: lane?.label),
                            attribution: recipe.attribution,
                            scaledFrom: shown.scaledFrom,
                            isSelected: isSelected(recipe),
                            action: { onPick(recipe) }
                        )
                    }
                }
            }
        }
    }

    private func displayed(_ recipe: Recipe) -> (recipe: Recipe, scaledFrom: String) {
        guard let size else { return (recipe, "") }
        let scaled = RecipeScaling.scaled(recipe, to: size)
        return (scaled.recipe, scaled.scaledFromLabel ?? "")
    }

    private func isSelected(_ recipe: Recipe) -> Bool {
        guard let selected else { return false }
        return RecipePickerMatch.isSame(recipe, selected)
    }
}

/// New recipe at the head of Mine. Same weight as Adjust: a label with a
/// plus, not a recipe row.
struct NewRecipeRow: View {
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: "plus")
                    .font(.system(size: 11, weight: .medium))
                Text(Copy.newRecipe)
            }
            .catalogueLabel()
            .padding(.vertical, 6)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The Recipe row's list as a sheet, for the brew form.
struct RecipePickerSheet: View {
    let card: CoffeeCard
    let method: BrewMethod?
    var size: RecipeSize? = nil
    var selected: Recipe? = nil
    let onPick: (Recipe) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                RecipePickerList(card: card, method: method, size: size, selected: selected) { recipe in
                    onPick(recipe)
                    dismiss()
                }
                .padding(.horizontal, 26)
                .padding(.top, 16)
                .padding(.bottom, 44)
            }
            .scrollIndicators(.hidden)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .tint(Palette.ink)
    }
}

/// Identity for the picker: a suggested Hoffman recipe is the same row as
/// the From the pros copy, even when the rules adjusted the temperature.
nonisolated enum RecipePickerMatch {
    static func isSame(_ a: Recipe, _ b: Recipe) -> Bool {
        if a.id == b.id { return true }
        if let left = a.referenceID, let right = b.referenceID { return left == right }
        return a.name == b.name && a.method == b.method && a.attribution == b.attribution
    }

    static func withoutDuplicate(_ pool: [Recipe], of suggested: Recipe?) -> [Recipe] {
        guard let suggested else { return pool }
        return pool.filter { !isSame($0, suggested) }
    }

    static func belongs(_ recipe: Recipe, to method: BrewMethod?) -> Bool {
        guard let method else { return true }
        return recipe.method.journeyTab == method.journeyTab
    }

    static func belongs(_ recipe: Recipe, to family: BrewerFamily) -> Bool {
        BrewKit.accepts(family, recipe.method)
    }
}

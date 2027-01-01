import SwiftUI

/// The recipes of one coffee: those made for it and those already brewed
/// with it, the newest first.
nonisolated enum CoffeeRecipeList {
    struct Row: Identifiable, Equatable, Sendable {
        let recipe: Recipe
        /// The last brew of this coffee made with it.
        let lastBrew: Brew?
        var id: UUID { recipe.id }

        /// "V60 · 15 g · 1:15 · 2:30", the parts that are known.
        func line(dripper: String?) -> String {
            [
                dripper ?? recipe.brewerKind.label,
                recipe.dose.map { "\(GrindRange.number($0)) g" },
                recipe.ratio,
                recipe.timeLabel,
            ]
            .compactMap { $0 }
            .joined(separator: " · ")
        }

        var ratingLabel: String? {
            guard let halves = lastBrew?.ratingHalves, halves > 0 else { return nil }
            return "★ \(GrindRange.number(Double(halves) / 2))"
        }
    }

    static func rows(for card: CoffeeCard, recipes: [Recipe]) -> [Row] {
        let used = Set(card.brews.compactMap(\.recipeID))
        return recipes
            .filter { $0.cardID == card.id || used.contains($0.id) }
            .map { recipe in
                Row(
                    recipe: recipe,
                    lastBrew: card.brews.filter { $0.recipeID == recipe.id }.max { $0.date < $1.date }
                )
            }
            .sorted { newest($0) > newest($1) }
    }

    private static func newest(_ row: Row) -> Date {
        max(row.recipe.createdAt, row.lastBrew?.date ?? .distantPast)
    }
}

struct CoffeeRecipesTab: View {
    let card: CoffeeCard
    var onCreate: () -> Void
    var onOpen: (Recipe) -> Void
    var onBrew: (Recipe) -> Void

    @Environment(RecipeStore.self) private var recipes
    @Environment(SetupStore.self) private var setup

    var body: some View {
        let rows = CoffeeRecipeList.rows(for: card, recipes: recipes.recipes)
        VStack(alignment: .leading, spacing: 12) {
            NewRecipeRow(action: onCreate)
            if rows.isEmpty {
                Text(Copy.noRecipesForThisCoffee)
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
            }
            ForEach(rows) { row in
                VStack(spacing: 0) {
                    HStack(alignment: .center, spacing: 12) {
                        Button { onOpen(row.recipe) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(row.recipe.name)
                                    .font(Typography.value)
                                    .foregroundStyle(Palette.ink)
                                    .lineLimit(1)
                                Text(row.line(dripper: dripper(row)))
                                    .font(Typography.tag)
                                    .foregroundStyle(Palette.inkMuted)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                if let rating = row.ratingLabel {
                                    Text(rating)
                                        .font(Typography.tag)
                                        .foregroundStyle(Palette.ink)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Button("Brew") { onBrew(row.recipe) }
                            .catalogueLabel()
                            .frame(minWidth: 44, minHeight: 44)
                            .accessibilityLabel("Brew \(row.recipe.name)")
                    }
                    .padding(.vertical, 10)
                    Rectangle().fill(Palette.hairline).frame(height: 1)
                }
            }
        }
    }

    /// The one it was last brewed in, by name; else the kind it is written for.
    private func dripper(_ row: CoffeeRecipeList.Row) -> String? {
        row.lastBrew?.equipmentIDs
            .compactMap { setup.equipment(id: $0) }
            .first { BrewKit.isCupboard($0.kind) }?
            .displayName
    }
}

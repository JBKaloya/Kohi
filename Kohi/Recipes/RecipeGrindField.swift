import SwiftUI

/// The grind of a recipe: a grinder of the kit and a number on it. The kit's
/// list comes first, then the whole catalogue; a pick from there joins the kit.
/// Without a grinder it is words, as it was.
struct RecipeGrindField: View {
    @Binding var recipe: Recipe

    @Environment(SetupStore.self) private var setup
    @Environment(\.appEnvironment) private var appEnvironment
    @State private var picking = false
    @State private var addingGrinder = false

    private var grinder: Equipment? {
        if let id = recipe.grind?.grinderId, let known = setup.equipment(id: id) { return known }
        return setup.preferredGrinder(for: recipe.method)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button { picking = true } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text("Grinder").catalogueLabel().frame(width: 74, alignment: .leading)
                    Text(grinder?.displayName ?? "Choose a grinder")
                        .font(Typography.value)
                        .foregroundStyle(grinder == nil ? Palette.inkMuted : Palette.ink)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Text(Copy.change).catalogueLabel()
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let grinder {
                RollingCounter(
                    "Grind",
                    value: value(on: grinder),
                    range: RecipeGrind.range(for: grinder, method: recipe.method),
                    unit: grinder.unitLabel,
                    labelWidth: 74
                )
                if let range = grinder.range(for: recipe.method) {
                    Text("Your range · \(GrindRange.number(range.low))–\(GrindRange.number(range.high)) \(grinder.unitLabel)")
                        .font(Typography.tag)
                        .foregroundStyle(Palette.inkMuted)
                }
                if let words = RecipeGrind.words(of: recipe) {
                    Text("Written as “\(words)”")
                        .font(Typography.tag)
                        .foregroundStyle(Palette.inkMuted)
                }
            } else {
                TextRow(label: "Grind", text: words, placeholder: "medium-fine", capitalization: .never)
            }
        }
        .sheet(isPresented: $picking) {
            CatalogPicker(
                title: "Grinder",
                entries: GrinderCatalog.entries(setup: setup),
                selectedID: grinder.map { CatalogID.kit($0.id) },
                onPick: pick,
                onAddManually: { addingGrinder = true }
            )
            .appEnvironment(appEnvironment)
        }
        .sheet(isPresented: $addingGrinder) {
            EquipmentSheet(kind: .grinder)
                .appEnvironment(appEnvironment)
        }
    }

    private var words: Binding<String> {
        Binding(
            get: { recipe.grindLabel },
            set: {
                recipe.grindLabel = $0
                recipe.grind = nil
            }
        )
    }

    private func value(on grinder: Equipment) -> Binding<Double?> {
        Binding(
            get: { recipe.grindSetting.value },
            set: { recipe = RecipeGrind.setting($0, on: grinder, in: recipe) }
        )
    }

    private func pick(_ entry: CatalogEntry) {
        let picked: Equipment?
        if let id = CatalogID.parseKit(entry.id) {
            picked = setup.equipment(id: id)
        } else {
            picked = ReferenceBase.grinder(id: entry.id).map {
                setup.adopt(Equipment(reference: $0), asDefaultIfFirstFor: recipe.method)
            }
        }
        guard let picked, picked.id != grinder?.id || recipe.grind?.grinderId == nil else { return }
        // Five clicks on one grinder are not five on another.
        let same = picked.id == grinder?.id
        recipe = RecipeGrind.setting(same ? recipe.grindSetting.value : nil, on: picked, in: recipe)
    }
}

enum GrinderCatalog {
    /// The kit, then every grinder of the catalogue not already in it.
    static func entries(setup: SetupStore) -> [CatalogEntry] {
        var entries = setup.grinders.map { item in
            CatalogEntry(
                id: CatalogID.kit(item.id),
                title: item.displayName,
                subtitle: item.adjustment?.label ?? "Grinder",
                subfamily: item.isManual == true ? "Manual" : item.isManual == false ? "Electric" : (item.adjustment?.label ?? "Grinder"),
                searchTerms: "\(item.brand) \(item.model)",
                owned: true
            )
        }
        let owned = Set(setup.grinders.compactMap(\.grinderRef))
        for grinder in ReferenceBase.grinders where !owned.contains(grinder.id) {
            entries.append(grinder.catalogEntry(owned: false))
        }
        return entries
    }
}

nonisolated enum RecipeGrind {
    /// The setting on a named grinder, and the words older builds read. The
    /// number comes first there: they take the first one they meet.
    static func setting(_ value: Double?, on grinder: Equipment, in recipe: Recipe) -> Recipe {
        var next = recipe
        next.grind = GrindSetting(grinderId: grinder.id, value: value)
        next.grindLabel = value.map { label($0, on: grinder) } ?? ""
        return next
    }

    static func label(_ value: Double, on grinder: Equipment) -> String {
        let unit = grinder.unitLabel
        let number = unit.isEmpty ? GrindRange.number(value) : "\(GrindRange.number(value)) \(unit)"
        return "\(number) · \(grinder.displayName)"
    }

    /// Words with no number in them, kept in sight until one is set.
    static func words(of recipe: Recipe) -> String? {
        let text = recipe.grindLabel.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty, recipe.grindSetting.value == nil else { return nil }
        return text
    }

    static func range(for grinder: Equipment, method: BrewMethod) -> NumberRange {
        let detented = grinder.adjustment?.isDetented == true
        let known = grinder.range(for: method).map { ($0.low + $0.high) / 2 }
        return NumberRange(
            min: 0,
            max: 200,
            step: detented ? 1 : 0.1,
            decimals: 1,
            default: known.map { $0.rounded() } ?? (detented ? 20 : 5)
        )
    }
}

import SwiftUI

/// Recipes as three views: every brew, the saved recipes, the reference catalogue.
struct RecipesScreen: View {
    @Environment(CardStore.self) private var store
    @Environment(RecipeStore.self) private var recipes
    @Environment(SetupStore.self) private var setup
    @Environment(AIFlags.self) private var flags
    @Environment(LooseBrewStore.self) private var looseBrews
    @Environment(\.appEnvironment) private var appEnvironment

    var onOpen: ((CoffeeCard) -> Void)?
    var onOpenBrew: ((CoffeeCard?, Brew) -> Void)?
    var onAgainBrew: ((CoffeeCard?, Brew) -> Void)?
    var onReadBrew: ((CoffeeCard?, Brew) -> Void)?
    /// Set for the parcours export. The remembered tab is left untouched.
    private let locksTab: Bool

    init(
        onOpen: ((CoffeeCard) -> Void)? = nil,
        onOpenBrew: ((CoffeeCard?, Brew) -> Void)? = nil,
        onAgainBrew: ((CoffeeCard?, Brew) -> Void)? = nil,
        onReadBrew: ((CoffeeCard?, Brew) -> Void)? = nil,
        initialTab: RecipeTab? = nil
    ) {
        self.onOpen = onOpen
        self.onOpenBrew = onOpenBrew
        self.onAgainBrew = onAgainBrew
        self.onReadBrew = onReadBrew
        self.locksTab = initialTab != nil
        if let initialTab {
            _tab = State(initialValue: initialTab)
        }
    }

    @State private var isAsking = false
    @State private var isShowingProfile = false
    @State private var tab: RecipeTab = .all
    /// Not kept: the tab is, the filters are not, so the screen never reopens
    /// narrowed without saying why.
    @State private var filters = ActiveFilters()
    @State private var showingMore = false
    @State private var opened: OpenedRecipe?
    @State private var didRestoreTab = false
    @State private var isNewRecipe = false
    @State private var editingRecipe: Recipe?
    /// A brew with no coffee yet, open on Add the coffee.
    @State private var addingCoffee: LooseCoffee?

    private struct LooseCoffee: Identifiable {
        let id: UUID
        var coffee: TastedCoffee
    }

    private struct OpenedRecipe: Identifiable {
        let id = UUID()
        let recipe: Recipe
        var scaled: ScaledRecipe?
        var card: CoffeeCard?
        var adjustments: [RecipeAdjustment] = []
        var provenance: RecipeProvenance?
        var grindShift = 0
        var isMine = false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            FilterBar(facets: RecipeFilters.facets(grinders: authorGrinders), active: $filters) {
                RecipeTabs(
                    selection: $tab,
                    showsAsk: flags.isOn(.ask),
                    onAsk: { isAsking = true }
                )
            }
            .padding(.horizontal, 26)
            .padding(.top, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if currentFilter.isActive {
                        filteredContent
                    } else {
                        switch tab {
                        case .all: allContent
                        case .reference: referenceContent
                        case .mine: mineContent
                        }
                    }
                }
                .padding(.horizontal, 26)
                .padding(.top, 8)
                .padding(.bottom, 190)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear(perform: restore)
        .onChange(of: tab) { _, value in
            guard !locksTab else { return }
            UserDefaults.standard.set(value.rawValue, forKey: Self.tabKey)
        }
        .sheet(isPresented: $isAsking) {
            AskSheet()
                .appEnvironment(appEnvironment)
        }
        .sheet(isPresented: $isShowingProfile) {
            ProfileSheet()
                .appEnvironment(appEnvironment)
        }
        .sheet(item: $opened) { opened in
            RecipeDetailSheet(
                recipe: opened.recipe,
                scaled: opened.scaled,
                adjustments: opened.adjustments,
                provenance: opened.provenance,
                forYourGrinder: grindState(opened.scaled?.recipe ?? opened.recipe, shift: opened.grindShift),
                card: opened.card,
                onDelete: opened.isMine ? { recipes.delete(opened.recipe) } : nil
            )
            .appEnvironment(appEnvironment)
        }
        .sheet(isPresented: $isNewRecipe) {
            StepBuilderSheet.creation(draft: RecipeCreation.blank(), asksMethod: true) { recipe in
                recipes.add(recipe)
            }
            .appEnvironment(appEnvironment)
        }
        .sheet(item: $editingRecipe) { recipe in
            StepBuilderSheet.adjusting(draft: recipe) { edited in
                recipes.update(edited)
            }
            .appEnvironment(appEnvironment)
        }
        .sheet(item: $addingCoffee, onDismiss: keepToldCoffee) { _ in
            LinkCoffeeSheet(coffee: toldCoffee) { card in
                guard let id = addingCoffee?.id else { return }
                looseBrews.link(id, to: card.id, in: store)
                addingCoffee = nil
            }
            .appEnvironment(appEnvironment)
        }
    }

    private var toldCoffee: Binding<TastedCoffee> {
        Binding(
            get: { addingCoffee?.coffee ?? TastedCoffee() },
            set: { addingCoffee?.coffee = $0 }
        )
    }

    /// What was written about the coffee stays on the brew, linked or not.
    private func keepToldCoffee() {
        guard let told = addingCoffee, var brew = looseBrews.brew(id: told.id) else { return }
        addingCoffee = nil
        guard brew.coffee != told.coffee else { return }
        brew.coffee = told.coffee
        looseBrews.save(brew)
    }

    // MARK: - All

    private var hasBrew: Bool {
        store.cards.contains { !$0.brews.isEmpty } || !looseBrews.isEmpty
    }

    private var logged: [LoggedBrew] {
        BrewArchive.recent(in: store.cards, loose: looseBrews.brews)
    }

    /// The per-coffee block. Filters never narrow it: with a filter on, the
    /// screen is the filtered recipes instead.
    private var suggestionItems: [(card: CoffeeCard, suggestion: RecipeSuggestion)] {
        RecipeSuggestions.items(
            from: store.cards,
            method: nil,
            mine: recipes.recipes,
            neighbours: store.cards
        )
    }

    private var suggestionHome: RecipeSuggestions.BlockHome {
        RecipeSuggestions.blockHome(hasBrew: hasBrew, count: suggestionItems.count)
    }

    private var visibleSuggestions: [(card: CoffeeCard, suggestion: RecipeSuggestion)] {
        showingMore ? suggestionItems : Array(suggestionItems.prefix(RecipeSuggestions.visibleCap))
    }

    @ViewBuilder
    private var allContent: some View {
        if suggestionHome == .all {
            suggestionBlock
        } else {
            brewArchive
        }
    }

    @ViewBuilder
    private var suggestionBlock: some View {
        if suggestionItems.isEmpty {
            if store.cards.isEmpty {
                Text("Scan a coffee first")
                    .font(Typography.body)
                    .foregroundStyle(Palette.inkMuted)
                    .padding(.top, 8)
            }
        } else {
            ForEach(visibleSuggestions, id: \.card.id) { item in
                let scaled = resized(item.suggestion.recipe)
                SuggestedRow(
                    suggestion: item.suggestion,
                    title: store.title(for: item.card),
                    compactLine: (scaled?.recipe ?? item.suggestion.recipe).compactLine,
                    scaledFrom: scaled?.scaledFromLabel ?? "",
                    onOpen: { onOpen?(item.card) }
                )
            }
            if !showingMore, suggestionItems.count > RecipeSuggestions.visibleCap {
                Button("More") { showingMore = true }
                    .catalogueLabel()
                    .padding(.top, 8)
            }
        }
    }

    private var brewArchive: some View {
        let rows = logged
        return BrewLog(
            brews: rows.map(\.brew),
            coffeeName: { brew in
                guard let row = rows.first(where: { $0.brew.id == brew.id }) else { return nil }
                guard let card = row.card else {
                    let told = row.brew.coffee?.trimmedName ?? ""
                    return told.isEmpty ? Copy.noCoffeeYet : told
                }
                return store.title(for: card)
            },
            onSelect: { brew in open(brew, with: onOpenBrew) },
            onAgain: onAgainBrew == nil ? nil : { brew in open(brew, with: onAgainBrew) },
            onRead: onReadBrew == nil ? nil : { brew in open(brew, with: onReadBrew) },
            onAddCoffee: { brew in
                addingCoffee = LooseCoffee(id: brew.id, coffee: brew.coffee ?? TastedCoffee())
            },
            needsCoffee: { brew in rows.first { $0.brew.id == brew.id }?.card == nil }
        )
    }

    private func open(_ brew: Brew, with action: ((CoffeeCard?, Brew) -> Void)?) {
        guard let row = logged.first(where: { $0.brew.id == brew.id }) else { return }
        action?(row.card, brew)
    }

    // MARK: - Reference

    private var filteredReferences: [Recipe] {
        ReferenceBase.recipes.filter { currentFilter.matches($0, origin: .reference) }
    }

    @ViewBuilder
    private var referenceContent: some View {
        ForEach(filteredReferences) { recipe in
            referenceRow(recipe)
        }

        Button("Edit kit") { isShowingProfile = true }
            .catalogueLabel()
            .padding(.top, 22)
    }

    private func referenceRow(_ recipe: Recipe) -> some View {
        let scaled = resized(recipe)
        return RecipeRowView(
            recipe: scaled?.recipe ?? recipe,
            provenance: RecipeRowView.provenance(of: recipe, under: RecipeTab.reference.label),
            attribution: recipe.attribution,
            scaledFrom: scaled?.scaledFromLabel ?? ""
        ) {
            opened = OpenedRecipe(
                recipe: recipe,
                scaled: scaled,
                provenance: .reference(recipe.attribution)
            )
        }
    }

    // MARK: - Filtered

    /// Mine and From the pros as one list, narrowed by every filter on.
    @ViewBuilder
    private var filteredContent: some View {
        let matches = RecipeFilters.recipes(
            mine: recipes.recipes,
            references: ReferenceBase.recipes,
            state: currentFilter
        )
        if matches.isEmpty {
            Text(Copy.noRecipeMatches)
                .font(Typography.tag)
                .foregroundStyle(Palette.inkMuted)
                .padding(.top, 8)
        } else {
            ForEach(matches) { match in
                switch match.origin {
                case .mine: mineRow(match.recipe)
                case .reference: referenceRow(match.recipe)
                }
            }
        }
    }

    // MARK: - Mine

    private var filteredMine: [Recipe] {
        recipes.recipes
            .filter { currentFilter.matches($0, origin: .mine) }
            .sorted { $0.createdAt > $1.createdAt }
    }

    @ViewBuilder
    private var mineContent: some View {
        NewRecipeRow { isNewRecipe = true }
        if filteredMine.isEmpty {
            Text("Save a brew as a recipe to keep it here")
                .font(Typography.tag)
                .foregroundStyle(Palette.inkMuted)
                .padding(.top, 8)
        } else {
            ForEach(filteredMine) { recipe in
                mineRow(recipe)
            }
        }
        // What you saved comes before what Kohi thinks of.
        if suggestionHome == .mine {
            suggestionBlock
                .padding(.vertical, 22)
        }

        insightsSection
    }

    private func mineRow(_ recipe: Recipe) -> some View {
        let scaled = resized(recipe)
        return RecipeRowView(
            recipe: scaled?.recipe ?? recipe,
            provenance: RecipeRowView.provenance(of: recipe, under: RecipeTab.mine.label),
            attribution: recipe.attribution.isEmpty
                ? CatalogueDate.happened(recipe.createdAt)
                : recipe.attribution,
            scaledFrom: scaled?.scaledFromLabel ?? ""
        ) {
            opened = OpenedRecipe(
                recipe: recipe,
                scaled: scaled,
                card: recipe.cardID.flatMap { store.card(id: $0) },
                provenance: .mine(recipe.name),
                isMine: true
            )
        }
        // A swipe needs a List, and this page is not one: it did nothing.
        .contextMenu {
            Button {
                editingRecipe = recipe
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            Button(role: .destructive) {
                recipes.delete(recipe)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    @ViewBuilder
    private var insightsSection: some View {
        let insights = InsightsEngine.insights(
            for: store.cards,
            equipment: setup.equipment,
            water: setup.waterProfiles
        )
        if !insights.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Insights").catalogueLabel()
                    .padding(.top, 28)
                VStack(spacing: 0) {
                    ForEach(Array(insights.enumerated()), id: \.element.id) { index, insight in
                        if index > 0 {
                            Rectangle().fill(Palette.hairline).frame(height: 1)
                        }
                        InsightRow(insight: insight)
                    }
                }
            }
        }
    }

    // MARK: - Filters & restore

    private var currentFilter: RecipeFilterState {
        RecipeFilterState(filters)
    }

    /// The recipe at the cup size picked in the filters, nil when none is.
    private func resized(_ recipe: Recipe) -> ScaledRecipe? {
        currentFilter.size.map { RecipeScaling.scaled(recipe, to: $0) }
    }

    private var authorGrinders: [String] {
        Array(Set(ReferenceBase.recipes.compactMap(\.authorGrinder))).sorted()
    }

    private var kitMethods: [BrewMethod] {
        var seen = Set<BrewMethod>()
        var ordered: [BrewMethod] = []
        for item in setup.equipment {
            for method in item.isDefaultFor where seen.insert(method).inserted {
                ordered.append(method)
            }
            if let family = item.brewerFamily, seen.insert(family.method).inserted {
                ordered.append(family.method)
            }
        }
        return ordered
    }

    private func restore() {
        guard !didRestoreTab else { return }
        didRestoreTab = true
        if !locksTab {
            if let raw = UserDefaults.standard.string(forKey: Self.tabKey),
               let stored = RecipeTab(rawValue: raw) {
                tab = stored
            } else {
                tab = .all
            }
        }
    }

    private func grindState(_ recipe: Recipe, shift: Int = 0) -> ForYourGrinder {
        GrindConversion.forYourGrinder(
            recipe: recipe,
            grinder: setup.preferredGrinder(for: recipe.method),
            calibrations: setup.calibrations,
            shift: shift
        )
    }

    private static let tabKey = "recipes.tab"
}

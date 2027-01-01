import CoreLocation
import SwiftUI

/// The one main screen. A vertical grid of cards on paper, a pinch to change how
/// many fit across, and a single button to add another.
struct GridScreen: View {
    let onScan: (ScanPurpose) -> Void
    /// Set by a scan that recognised a coffee already on the shelf.
    @Binding var openCard: CoffeeCard?
    /// A café card scanned after *A cup at…*, waiting for its tasting.
    @Binding var cupScan: CupScan?
    /// A scan that filed itself without the form, offered Undo and Edit.
    var filedCard: Binding<CoffeeCard?> = .constant(nil)
    var scanFailed: Binding<Bool> = .constant(false)

    @Environment(RecipeStore.self) private var recipes
    @Environment(CardStore.self) private var store
    @Environment(TastingStore.self) private var tastings
    @Environment(LooseBrewStore.self) private var looseBrews
    @Environment(CardLookStore.self) private var looks
    @Environment(AccountStore.self) private var account
    @Environment(SetupStore.self) private var setup
    @Environment(IntentRouter.self) private var router
    @Environment(\.appEnvironment) private var appEnvironment
    @Environment(\.displayScale) private var displayScale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(PlaceIndex.self) private var places
    @Environment(LotFlags.self) private var lotFlags

    @State private var density: GridDensity = .launch
    @State private var densityChanges = 0
    @State private var gridWidth: CGFloat = 0
    /// Live magnification during a pinch. `@GestureState` resets to 1 when the
    /// gesture ends *or is cancelled*, which prevents hit-testing drift.
    @GestureState private var pinch: CGFloat = 1
    @State private var selection: CoffeeCard?
    @State private var searchText = ""
    @State private var methodFilter: BrewMethod?
    @State private var flavorFilter: String?
    @State private var placeFilter: String?
    @State private var scrolledDown = false
    @State private var showProfile = false
    @State private var tab: CatalogueTab = .coffees
    /// A recipe chosen in the Recipes tab, handed to the card it opens.
    @State private var pendingRecipe: Recipe?
    @State private var pendingScale: RecipeSize?
    /// Set when a shortcut asked for a brew rather than a tap.
    @State private var startsBrew = false
    @State private var scrollToSuggested = false
    @State private var composesTasting = false
    @State private var openedTasting: Tasting?
    @State private var openedPlace: PlaceGroup?
    @State private var isPickingCoffee = false
    @State private var isAskingFromFAB = false
    @State private var brewCoffee: CoffeeCard?
    /// Set by Skip on Which coffee?, read once the picker has gone.
    @State private var brewsWithoutCoffee = false
    @State private var flow: BrewSession?
    /// One precise fix, taken only when location is already allowed.
    @State private var nearby = NearbyPlaces(accuracy: kCLLocationAccuracyNearestTenMeters)
    @State private var askingScan: PlaceSuggestion?
    @State private var answeredScan: ScanPurpose?
    @Namespace private var namespace
    /// Selection mode, opened by a long press: ids in pick order, coffees
    /// and tastings alike. Nil when off.
    @State private var picking: [UUID]?
    /// The press that opened the mode ends as a tap; that tap is not a pick.
    @State private var pickingSince = Date.distantPast
    /// Picks refused past the compare limit; the bar nudges on each.
    @State private var pickRefusals = 0
    @State private var confirmsPickDelete = false
    @State private var comparePick: ComparePick?
    @State private var undoText: String?
    @State private var editingFiled: CoffeeCard?

    private var filteredCards: [CoffeeCard] {
        store.cards.filter { card in
            if let methodFilter {
                guard card.brews.contains(where: { $0.method == methodFilter })
                        || card.brewMethod == methodFilter else { return false }
            }
            if let flavorFilter {
                guard store.flavorIDs(for: card).contains(flavorFilter) else { return false }
            }
            if let placeFilter {
                guard card.place?.name == placeFilter else { return false }
            }
            if searchText.isEmpty { return true }
            return card.name.localizedCaseInsensitiveContains(searchText)
                || card.roaster.localizedCaseInsensitiveContains(searchText)
                || card.country.localizedCaseInsensitiveContains(searchText)
                || card.region.localizedCaseInsensitiveContains(searchText)
                || card.variety.localizedCaseInsensitiveContains(searchText)
                || card.process.localizedCaseInsensitiveContains(searchText)
                || card.tastingNotes.contains { $0.localizedCaseInsensitiveContains(searchText) }
                || (card.place?.name.localizedCaseInsensitiveContains(searchText) ?? false)
                || card.declaredFlavors.contains { $0.displayName.localizedCaseInsensitiveContains(searchText) }
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.paper.ignoresSafeArea()

                VStack(spacing: 0) {
                    if showsTabs {
                        CatalogueTabs(selection: $tab)
                    }

                    switch tab {
                    case .coffees:
                        if store.cards.isEmpty && store.forming == nil && searchText.isEmpty && methodFilter == nil && flavorFilter == nil && placeFilter == nil {
                            EmptyStateView(onAddTasting: {
                                tab = .tastings
                                composesTasting = true
                            })
                            .frame(maxHeight: .infinity)
                        } else {
                            VStack(spacing: 0) {
                                if shouldShowSearch { searchChips }
                                grid
                            }
                        }
                    case .recipes:
                        RecipesScreen(
                            onOpen: { card in
                                scrollToSuggested = true
                                selection = card
                            },
                            onOpenBrew: { card, brew in
                                flow = savedBrew(brew, on: card)
                            },
                            onAgainBrew: { card, brew in
                                flow = again(brew, on: card)
                            },
                            onReadBrew: { card, brew in
                                let session = savedBrew(brew, on: card)
                                session.opensRead = true
                                session.frozenCorrection = SuggestedCorrection.fallback(
                                    from: brew,
                                    card: session.card,
                                    equipment: setup.equipment,
                                    filterStock: setup.filterStock,
                                    tasting: TastingIntent.confirmed(from: brew.notes)
                                )
                                flow = session
                            }
                        )
                    case .tastings:
                        TastingsScreen(
                            onAdd: { composesTasting = true },
                            opened: $openedTasting,
                            openedPlace: $openedPlace,
                            picking: picking,
                            onPick: pick,
                            onStartPicking: startPicking
                        )
                    }
                }
            }
            .overlay(alignment: .bottom) {
                VStack(spacing: 16) {
                    if scanFailed.wrappedValue {
                        UndoBanner(text: Copy.scanNotRead)
                            .transition(.opacity)
                    }
                    if let filed = filedCard.wrappedValue {
                        UndoBanner(
                            text: Copy.coffeeFiled,
                            onEdit: {
                                editingFiled = store.card(id: filed.id) ?? filed
                                withAnimation(Motion.quick) { filedCard.wrappedValue = nil }
                            },
                            onUndo: {
                                if let card = store.card(id: filed.id) { store.delete(card) }
                                withAnimation(Motion.quick) { filedCard.wrappedValue = nil }
                            }
                        )
                        .transition(.opacity)
                    }
                    if let undoText {
                        UndoBanner(text: undoText, onUndo: {
                            store.undoDeletion()
                            tastings.undoDeletion()
                            self.undoText = nil
                        })
                        .transition(.opacity)
                    }
                    if let picking {
                        PickBar(
                            count: picking.count,
                            showsCompare: lotFlags.isOn(.brewCompare),
                            refusals: pickRefusals,
                            onCompare: { comparePick = ComparePick(series: compareSeries(picking)) },
                            onDelete: { confirmsPickDelete = true }
                        )
                    } else if tab == .coffees {
                        HStack(spacing: 16) {
                            ScanButton(action: scanTapped)
                            FaceSwitchButton()
                        }
                    } else if tab == .tastings {
                        if !tastings.isEmpty {
                            CircleButton(
                                systemName: "plus",
                                accessibilityLabel: Copy.addTasting
                            ) {
                                composesTasting = true
                            }
                        }
                    } else {
                        // Two glass buttons side by side: brew and ask.
                        HStack(spacing: 16) {
                            CircleButton(
                                systemName: "cup.and.saucer",
                                accessibilityLabel: "Start a brew"
                            ) {
                                isPickingCoffee = true
                            }
                            CircleButton(
                                showsCoffeeMark: true,
                                accessibilityLabel: "Ask"
                            ) {
                                isAskingFromFAB = true
                            }
                        }
                    }
                }
                .padding(.bottom, 26)
            }
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar(selection == nil ? .automatic : .hidden, for: .navigationBar)
            .confirmationDialog(
                deletePrompt,
                isPresented: $confirmsPickDelete,
                titleVisibility: .visible
            ) {
                Button(Copy.delete, role: .destructive) { deletePicked() }
            }
            .sheet(item: $comparePick) { pick in
                CompareView(series: pick.series)
                    .appEnvironment(appEnvironment)
            }
            .task(id: undoText) {
                guard undoText != nil else { return }
                try? await Task.sleep(for: CardStore.undoWindow)
                guard !Task.isCancelled else { return }
                withAnimation(Motion.quick) { undoText = nil }
            }
            .task(id: filedCard.wrappedValue?.id) {
                guard filedCard.wrappedValue != nil else { return }
                try? await Task.sleep(for: CardStore.undoWindow)
                guard !Task.isCancelled else { return }
                withAnimation(Motion.quick) { filedCard.wrappedValue = nil }
            }
            .task(id: scanFailed.wrappedValue) {
                guard scanFailed.wrappedValue else { return }
                try? await Task.sleep(for: CardStore.undoWindow)
                guard !Task.isCancelled else { return }
                withAnimation(Motion.quick) { scanFailed.wrappedValue = false }
            }
            .sheet(item: $editingFiled) { card in
                CardEditSheet(card: card, isNew: false) { store.update($0) }
                    .appEnvironment(appEnvironment)
            }
            .modifier(ConditionalSearchModifier(
                text: $searchText,
                isEnabled: shouldShowSearch
            ))
            .onChange(of: shouldShowSearch) { _, show in
                if !show {
                    searchText = ""
                    methodFilter = nil
                    flavorFilter = nil
                    placeFilter = nil
                }
            }
            .haptic(.densityChange, trigger: densityChanges)
            .task(id: looks.global) {
                guard looks.global == .kohi else { return }
                try? await Task.sleep(for: .milliseconds(300))
                for card in store.cards {
                    if Task.isCancelled { return }
                    guard looks.resolved(card) == .kohi else { continue }
                    await CardComposer.shared.ensureTile(for: card)
                }
            }
            .toolbar {
                ToolbarItem(placement: .principal) {
                    if let picking {
                        Text("\(picking.count) selected")
                            .font(Typography.tag)
                            .foregroundStyle(Palette.ink)
                    } else {
                        Text("Kohi")
                            .font(Typography.brand)
                            .foregroundStyle(Palette.ink)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if picking != nil {
                        Button("Done") { withAnimation(Motion.quick) { picking = nil } }
                            .fontWeight(.medium)
                    } else {
                        Button {
                            showProfile = true
                        } label: {
                            Image(systemName: account.isSignedIn ? "person.crop.circle.fill" : "person.crop.circle")
                        }
                    }
                }
            }
            .sheet(isPresented: $showProfile) {
                ProfileSheet()
                    .appEnvironment(appEnvironment)
            }
            .sheet(isPresented: $isPickingCoffee) {
                RecipeCoffeePicker(
                    picked: $brewCoffee,
                    showsJourneyChrome: true,
                    onSkip: { brewsWithoutCoffee = true }
                )
                    .appEnvironment(appEnvironment)
            }
            .sheet(isPresented: $isAskingFromFAB) {
                AskSheet()
                    .appEnvironment(appEnvironment)
            }
            .onChange(of: brewCoffee) { _, card in
                guard let card else { return }
                let suggestion = RecipeRules.suggestion(
                    for: card,
                    method: nil,
                    mine: recipes.recipes,
                    neighbours: store.cards
                )
                flow = BrewSession(
                    card: card,
                    suggested: suggestion?.recipe,
                    fromCard: false,
                    setup: setup
                )
                brewCoffee = nil
            }
            .onChange(of: brewsWithoutCoffee) { _, skipped in
                guard skipped else { return }
                brewsWithoutCoffee = false
                flow = BrewSession.withoutCoffee(store: looseBrews, setup: setup)
            }
            .fullScreenCover(item: $flow) { session in
                BrewFlowHost(
                    session: session,
                    onDismiss: { flow = nil },
                    onAgain: { seed in
                        flow = again(seed, on: session.hasCard ? session.card : nil)
                    },
                    onDelete: session.hasCard || session.mode != .edit ? nil : {
                        looseBrews.delete(session.brew)
                        BrewDraft.clear()
                        flow = nil
                    }
                )
                .hostsKeyboardBar()
                .appEnvironment(appEnvironment)
            }
            .navigationDestination(item: $selection) { card in
                CardDetailView(
                    card: card,
                    seedRecipe: pendingRecipe,
                    seedSize: pendingScale,
                    startsBrew: startsBrew,
                    startsAtSuggested: scrollToSuggested,
                    startsOn: startsBrew ? .brews : .coffee
                )
                    .appEnvironment(appEnvironment)
                    .modifier(ZoomTransitionModifier(id: card.id, namespace: namespace))
            }
            .onChange(of: selection) { _, card in
                // The recipe is spent once the card has it; coming back to the
                // card later should not reopen a brew sheet.
                if card == nil {
                    pendingRecipe = nil
                    pendingScale = nil
                    startsBrew = false
                    scrollToSuggested = false
                }
            }
            .onChange(of: openCard?.id) { _, _ in
                guard let card = openCard else { return }
                selection = store.card(id: card.id) ?? card
                openCard = nil
            }
            .navigationDestination(item: $openedTasting) { tasting in
                TastingDetailView(tastingID: tasting.id)
                    .appEnvironment(appEnvironment)
            }
            .navigationDestination(item: $openedPlace) { group in
                PlaceTastingsView(place: group.place, placeID: group.placeID)
                    .appEnvironment(appEnvironment)
            }
            .fullScreenCover(isPresented: $composesTasting) {
                TastingFlow(onSaved: { _ in showTastings() })
                    .hostsKeyboardBar()
                    .appEnvironment(appEnvironment)
            }
            .fullScreenCover(item: $cupScan) { cup in
                TastingFlow(place: cup.place, scan: cup.scan, onSaved: { _ in showTastings() })
                    .hostsKeyboardBar()
                    .appEnvironment(appEnvironment)
            }
            .sheet(item: $askingScan, onDismiss: {
                guard let purpose = answeredScan else { return }
                answeredScan = nil
                onScan(purpose)
            }) { suggestion in
                ScanIntentSheet(suggestion: suggestion) { answer in
                    if let fix = nearby.locator.fix {
                        ScanSpots.record(answer, at: fix)
                    }
                    answeredScan = answer == .cup ? .cup(suggestion) : .bag
                    askingScan = nil
                }
            }
            .task(id: tab) { refreshFix() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { refreshFix() }
                if phase == .background {
                    store.commitHeldDeletion()
                    tastings.commitHeldDeletion()
                }
            }
            .task(id: nearby.coordinate?.latitude) {
                guard nearby.coordinate != nil else { return }
                places.beginGeocoding()
                await nearby.searchCafes()
            }
            .task { await openFirstCardIfRequested() }
            .onReceive(NotificationCenter.default.publisher(for: BrewDraft.resumeNotification)) { _ in
                if let payload = BrewDraft.load(),
                   let session = BrewDraft.session(from: payload, store: store, recipes: recipes, looseBrews: looseBrews, setup: setup) {
                    flow = session
                }
            }
            .task { handleIntent() }
            .onChange(of: router.pending) { _, _ in handleIntent() }
        }
        .tint(Palette.ink)
    }

    /// A saved brew reopened on It's done. One without a coffee still has
    /// somewhere to save.
    private func savedBrew(_ brew: Brew, on card: CoffeeCard?) -> BrewSession {
        guard let card else {
            return BrewSession.withoutCoffee(
                existing: brew, mode: .edit, start: .after, store: looseBrews, setup: setup
            )
        }
        return BrewSession(card: card, existing: brew, mode: .edit, start: .after, setup: setup)
    }

    private func again(_ brew: Brew, on card: CoffeeCard?) -> BrewSession {
        let prepared = BrewPrefill.preparedAgain(from: brew, setup: setup)
        let recipe = brew.recipeSnapshot.map(Recipe.init(snapshot:))
        guard let card else {
            return BrewSession.withoutCoffee(
                recipe: recipe,
                existing: prepared.brew,
                start: .dial,
                lastApplication: prepared.application,
                store: looseBrews,
                setup: setup
            )
        }
        return BrewSession(
            card: card,
            recipe: recipe,
            existing: prepared.brew,
            start: .dial,
            lastApplication: prepared.application,
            setup: setup
        )
    }

    /// The fix is already there, or the home does not ask for one.
    private func refreshFix() {
        guard tab == .coffees else { return }
        HomeFix.refresh(nearby.locator, isAuthorized: PlaceLocator.isAuthorized)
    }

    /// Never waits for the GPS: whatever fix is there decides.
    private func scanTapped() {
        let around = nearby.suggestions(roaster: "", index: places, tastings: tastings.tastings)
        let intent = ScanIntent.decide(
            fix: nearby.locator.fix,
            yours: around.filter { $0.source == .yours },
            seeds: around.filter { $0.source == .seed },
            maps: nearby.cafes,
            spots: ScanSpots.load(),
            now: .now
        )
        switch intent {
        case .bag: onScan(.bag)
        case .ask(let suggestion): askingScan = suggestion
        }
    }

    /// A saved tasting lands at the top of the Tastings tab.
    private func showTastings() {
        withAnimation(Motion.snappy) { tab = .tastings }
    }

    /// A shortcut asked for a brew. It opens the coffee it named, or the one
    /// you last brewed, and lands on the brew sheet — never writing anything
    /// on its own.
    private func handleIntent() {
        guard case .logBrew(let coffee, let method)? = router.take() else { return }

        let card = coffee.flatMap { name in
            store.cards.first { $0.name.localizedCaseInsensitiveContains(name) }
        } ?? preferredCard(for: method)

        guard let card else { return }
        tab = .coffees
        flow = BrewSession(card: card, fromCard: false, setup: setup)
    }

    /// The coffee a brew most likely belongs to: the one most recently brewed
    /// with that method, else the most recent card.
    private func preferredCard(for method: BrewMethod?) -> CoffeeCard? {
        guard let method else { return store.cards.first }
        let brewed = store.cards
            .filter { card in card.brews.contains { $0.method == method } }
            .max { a, b in
                (a.brews.first?.date ?? .distantPast) < (b.brews.first?.date ?? .distantPast)
            }
        return brewed ?? store.cards.first
    }

    /// Three pages of a 3-column grid ≈ 20 cards, plus enough scrolling to
    /// signal that the user is browsing, not just glancing. Search reads the
    /// archive, so it belongs to the Coffees side only.
    private var shouldShowSearch: Bool {
        tab == .coffees && store.cards.count >= 20 && (scrolledDown || !searchText.isEmpty || methodFilter != nil || flavorFilter != nil || placeFilter != nil)
    }

    private var searchChips: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !searchMethods.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(searchMethods) { method in
                            TagChip(text: method.label, isSelected: methodFilter == method) {
                                methodFilter = methodFilter == method ? nil : method
                            }
                        }
                    }
                }
            }
            if !searchFlavors.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(searchFlavors, id: \.id) { tag in
                            TagChip(text: tag.displayName, isSelected: flavorFilter == tag.id) {
                                flavorFilter = flavorFilter == tag.id ? nil : tag.id
                            }
                        }
                    }
                }
            }
            if !searchPlaces.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 7) {
                        ForEach(searchPlaces, id: \.self) { place in
                            TagChip(text: place, isSelected: placeFilter == place) {
                                placeFilter = placeFilter == place ? nil : place
                            }
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var searchMethods: [BrewMethod] {
        BrewMethod.allCases.filter { method in
            store.cards.contains { $0.brews.contains { $0.method == method } || $0.brewMethod == method }
        }
    }

    private var searchFlavors: [FlavorTag] {
        var seen = Set<String>()
        var tags: [FlavorTag] = []
        for card in store.cards {
            for id in store.flavorIDs(for: card) where seen.insert(id).inserted {
                tags.append(FlavorTag(id: id))
            }
        }
        return Array(tags.prefix(16))
    }

    private var searchPlaces: [String] {
        var seen = Set<String>()
        return store.cards.compactMap { card -> String? in
            guard let name = card.place?.name, !name.isEmpty, seen.insert(name).inserted else { return nil }
            return name
        }
    }

    /// An empty archive does not need tabs yet; they appear once there is
    /// anything to switch between, or once someone went to Tastings from the
    /// empty state.
    private var showsTabs: Bool {
        !store.cards.isEmpty || !tastings.isEmpty || tab != .coffees
    }

    private var grid: some View {
        GeometryReader { proxy in
            let metrics = Metrics(width: proxy.size.width, density: density)

            ScrollViewReader { scroller in
                ScrollView {
                    LazyVGrid(columns: metrics.columns, spacing: density.spacing) {
                        // Where the card will land. On landing the card
                        // itself takes this place and finishes the picture.
                        if let forming = store.forming, forming.stage != .landing {
                            FormingTile(forming: forming, width: metrics.tileWidth)
                                .id(forming.id)
                        }
                        ForEach(filteredCards) { card in
                            CardTile(
                                card: card,
                                width: metrics.tileWidth,
                                namespace: namespace
                            ) {
                                if picking != nil { pick(card.id) } else { selection = card }
                            }
                            .overlay(alignment: .topTrailing) {
                                if let picking {
                                    PickMark(number: picking.firstIndex(of: card.id).map { $0 + 1 })
                                }
                            }
                            .opacity(CompareSelection.isMuted(card.id, in: picking) ? 0.4 : 1)
                            .simultaneousGesture(
                                LongPressGesture(minimumDuration: Self.pickPress).onEnded { _ in startPicking(card.id) },
                                including: picking == nil ? .all : .subviews
                            )
                            .accessibilityAddTraits(picking?.contains(card.id) == true ? .isSelected : [])
                            .id(card.id)
                        }
                    }
                    .animation(Motion.snappy, value: store.forming?.id)
                    .padding(.horizontal, density.horizontalPadding)
                    .padding(.top, 16)
                    .padding(.bottom, 190)
                }
                .scrollIndicators(.hidden)
                .onScrollGeometryChange(for: Bool.self) { geo in
                    geo.contentOffset.y > 200
                } action: { _, past in
                    withAnimation(Motion.snappy) { scrolledDown = past }
                }
                .scaleEffect(pinchScale, anchor: .center)
                .simultaneousGesture(pinchGesture, including: picking == nil ? .all : .subviews)
                .onChange(of: store.landingCardID) { _, landing in
                    // A new card goes to the top of the archive, so bring the
                    // top of the archive into view to watch it arrive.
                    guard let landing else { return }
                    withAnimation(Motion.gentle) {
                        scroller.scrollTo(landing, anchor: .top)
                    }
                }
                .onChange(of: store.forming?.id) { _, forming in
                    guard let forming else { return }
                    withAnimation(Motion.gentle) {
                        scroller.scrollTo(forming, anchor: .top)
                    }
                }
            }
        }
        .ignoresSafeArea(edges: .bottom)
        .background {
            GeometryReader { geo in
                Color.clear.preference(key: WidthKey.self, value: geo.size.width)
            }
        }
        .onPreferenceChange(WidthKey.self) { width in
            let isFirstLayout = gridWidth == 0 && width > 0
            gridWidth = width
            if isFirstLayout { prewarmFirstPage() }
        }
    }

    /// Two columns read from the 1024 bucket, so the first page decodes large
    /// tiles. Starting them before the cells ask keeps the first scroll smooth.
    private func prewarmFirstPage() {
        let bucket = ThumbnailCache.bucket(forWidth: tileWidth(for: density), scale: displayScale)
        for card in store.cards.prefix(Motion.Grid.launchPrewarmCount) {
            ThumbnailCache.shared.warm(card, buckets: [bucket])
        }
    }

    // MARK: - Selection mode

    static let pickPress = 0.45

    private func startPicking(_ id: UUID) {
        guard picking == nil else { return }
        pickingSince = .now
        withAnimation(Motion.quick) { picking = [id] }
    }

    private func pick(_ id: UUID) {
        guard let current = picking, Date.now.timeIntervalSince(pickingSince) > 0.6 else { return }
        if CompareSelection.refuses(id, in: current) {
            pickRefusals += 1
            return
        }
        withAnimation(Motion.quick) { picking = CompareSelection.toggling(id, in: current) }
    }

    /// A coffee compares as its median; a tasting as itself.
    private func compareSeries(_ ids: [UUID]) -> [CompareSeries] {
        ids.compactMap { id in
            if let card = store.card(id: id) {
                let tasted = tastings.tastings.filter { $0.cardID == card.id }
                return .coffee(card, tasted: tasted, ink: CompareSeries.ink(of: card))
            }
            if let tasting = tastings.tasting(id: id) {
                let card = tasting.cardID.flatMap(store.card(id:))
                return .tasting(tasting, card: card, ink: card.map(CompareSeries.ink(of:)))
            }
            return nil
        }
    }

    private var pickedSplit: (cards: Set<UUID>, tastings: Set<UUID>) {
        let ids = picking ?? []
        let cards = Set(ids.filter { store.card(id: $0) != nil })
        return (cards, Set(ids).subtracting(cards))
    }

    private var deletePrompt: String {
        let split = pickedSplit
        switch (split.cards.count, split.tastings.count) {
        case (let c, 0): return Copy.deleteCoffees(c)
        case (0, let t): return Copy.deleteTastings(t)
        case (let c, let t): return Copy.deleteMixed(coffees: c, tastings: t)
        }
    }

    private func deletePicked() {
        let split = pickedSplit
        if !split.cards.isEmpty { store.deleteLater(split.cards) }
        if !split.tastings.isEmpty { tastings.deleteLater(split.tastings) }
        withAnimation(Motion.quick) {
            picking = nil
            undoText = split.tastings.isEmpty
                ? Copy.coffeesDeleted(split.cards.count)
                : split.cards.isEmpty
                    ? Copy.tastingsDeleted(split.tastings.count)
                    : Copy.itemsDeleted(split.cards.count + split.tastings.count)
        }
    }

    /// Damped so a wild pinch does not throw the grid off screen before it snaps.
    private var pinchScale: CGFloat {
        let damped = 1 + (pinch - 1) * Motion.Grid.pinchDamping
        return min(max(damped, Motion.Grid.pinchClamp.lowerBound), Motion.Grid.pinchClamp.upperBound)
    }

    private var pinchGesture: some Gesture {
        MagnifyGesture(minimumScaleDelta: Motion.Grid.minimumScaleDelta)
            .updating($pinch) { value, state, _ in
                state = value.magnification
            }
            .onEnded { value in
                let target = density.stepped(by: value.magnification)
                if target != density {
                    densityChanges += 1
                    prewarm(for: target)
                }
                withAnimation(Motion.snappy) { density = target }
            }
    }

    /// One and two columns read from the 1024 bucket, three and four from 512,
    /// so only a pinch across that boundary needs anything decoded. When it
    /// happens, get ahead of it for the cards most likely to be on screen.
    private func prewarm(for target: GridDensity) {
        let current = ThumbnailCache.bucket(forWidth: tileWidth(for: density), scale: displayScale)
        let next = ThumbnailCache.bucket(forWidth: tileWidth(for: target), scale: displayScale)
        guard current != next else { return }
        for card in store.cards.prefix(Motion.Grid.prewarmCount) {
            ThumbnailCache.shared.warm(card, buckets: [next])
        }
    }

    private func tileWidth(for density: GridDensity) -> CGFloat {
        Metrics(width: gridWidth, density: density).tileWidth
    }

    /// Development shortcut: `SIMCTL_CHILD_KOHI_OPEN_FIRST=1` opens the newest
    /// card on launch so the detail view can be iterated on without tapping.
    private func openFirstCardIfRequested() async {
        #if DEBUG
        guard DebugHooks.opensFirstCard else { return }
        try? await Task.sleep(for: .seconds(1))
        selection = store.cards.first
        #endif
    }

    private struct Metrics {
        let columns: [GridItem]
        let tileWidth: CGFloat

        init(width: CGFloat, density: GridDensity) {
            let spacing = density.spacing
            let available = width
                - density.horizontalPadding * 2
                - spacing * CGFloat(density.columns - 1)
            tileWidth = max(1, available / CGFloat(density.columns))
            columns = Array(
                repeating: GridItem(.flexible(), spacing: spacing, alignment: .top),
                count: density.columns
            )
        }
    }
}

// MARK: - Backward compatibility helpers

private struct WidthKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

/// Shows the search bar only when the card collection is large enough to warrant it.
private struct ConditionalSearchModifier: ViewModifier {
    @Binding var text: String
    var isEnabled: Bool

    func body(content: Content) -> some View {
        if isEnabled {
            content.searchable(
                text: $text,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: Placeholders.text(.searchQuery)
            )
        } else {
            content
        }
    }
}

private struct ZoomTransitionModifier: ViewModifier {
    let id: UUID
    let namespace: Namespace.ID

    func body(content: Content) -> some View {
        if #available(iOS 26, *) {
            content.navigationTransition(.zoom(sourceID: id, in: namespace))
        } else {
            content
        }
    }
}

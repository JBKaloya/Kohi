import SwiftUI

/// The cupboard, the tap, and the account — one paper sheet.
///
/// No Angusta title. The passport reads first, then five folds, shut. The
/// order answers how often you come back: the kit changes once a month,
/// calibration once a season, intelligence once, the account never, and the
/// test bench is not meant to survive the first release — so it sits last and
/// says so by being dimmer than everything above it.
///
/// Account is a row that opens the existing system List, and only when
/// Supabase is configured.
struct ProfileSheet: View {
    @Environment(SetupStore.self) private var setup
    @Environment(LotFlags.self) private var lotFlags
    @AppStorage(BrewSound.key) private var brewSounds = true
    @Environment(AIFlags.self) private var flags
    @Environment(AIEventLog.self) private var aiEvents
    @Environment(AccountStore.self) private var account
    @Environment(SetupFlowController.self) private var flow
    @Environment(CardLookStore.self) private var looks
    @Environment(CardStore.self) private var store
    @Environment(RecipeStore.self) private var recipes
    @Environment(StampLibrary.self) private var stamps
    @Environment(StampRefresh.self) private var refresh
    @Environment(RoasterStore.self) private var roasters
    @Environment(TastingStore.self) private var tastings
    @Environment(LooseBrewStore.self) private var looseBrews
    @Environment(SurfaceStore.self) private var surfaces
    @Environment(\.appEnvironment) private var appEnvironment
    @Environment(\.dismiss) private var dismiss

    @State private var editing: Equipment?
    @State private var addingKind: EquipmentKind?
    @State private var editingWater: WaterProfile?
    @State private var isAddingWater = false
    @State private var editingFilter: FilterStock?
    @State private var isAddingFilter = false
    @State private var isConverting = false
    @State private var isShowingAccount = false
    @State private var isShowingFlow = false
    @State private var confirmResetKit = false
    @State private var confirmMerge = false
    @State private var openFold: Fold?

    /// The five zones. One is open at a time, and none at the start: the sheet
    /// opens on the passport and a short table of contents.
    private enum Fold: Hashable {
        case kit
        case calibration
        case intelligence
        case account
        case bench
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    passportSection
                        .padding(.bottom, 14)
                    kitFold
                    calibrationFold
                    intelligenceFold
                    accountFold
                    benchFold
                }
                .padding(.horizontal, 26)
                .padding(.top, 28)
                .padding(.bottom, 48)
            }
            .scrollIndicators(.hidden)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.medium)
                }
            }
        }
        .tint(Palette.ink)
        .onDisappear { refresh.cancel() }
        .sheet(item: $editing) { item in
            EquipmentSheet(equipment: item)
                .appEnvironment(appEnvironment)
        }
        .sheet(item: $addingKind) { kind in
            EquipmentSheet(kind: kind)
                .appEnvironment(appEnvironment)
        }
        .sheet(item: $editingWater) { profile in
            WaterSheet(profile: profile)
                .appEnvironment(appEnvironment)
        }
        .sheet(isPresented: $isAddingWater) {
            WaterSheet(profile: nil)
                .appEnvironment(appEnvironment)
        }
        .sheet(item: $editingFilter) { stock in
            FilterSheet(stock: stock)
                .appEnvironment(appEnvironment)
        }
        .sheet(isPresented: $isAddingFilter) {
            FilterSheet(defaultFor: defaultFilterBrewerID)
                .appEnvironment(appEnvironment)
        }
        .sheet(isPresented: $isConverting) {
            GrindConverterSheet()
                .appEnvironment(appEnvironment)
        }
        .sheet(isPresented: $isShowingAccount) {
            AccountSheet()
                .appEnvironment(appEnvironment)
        }
        .sheet(isPresented: $isShowingFlow, onDismiss: { flow.dismissed() }) {
            SetupFlowSheet(kitIsEmpty: setup.kitIsEmpty)
                .appEnvironment(appEnvironment)
        }
        .confirmationDialog("Reset kit?", isPresented: $confirmResetKit, titleVisibility: .visible) {
            Button("Reset kit", role: .destructive) { setup.resetKit() }
        }
    }

    private var defaultFilterBrewerID: UUID? {
        setup.equipment(.brewer).first { !$0.resolvedFilterShapes.isEmpty }?.id
    }

    // MARK: - Passport

    /// The only thing on this sheet that is read rather than changed, so it is
    /// the only thing above the folds.
    ///
    /// An archive with nothing in it has nothing to say, but it does not just
    /// vanish: brief #10's affordance rule says nothing disappears on a
    /// computed condition without saying why, so the card gives way to the one
    /// line that explains it.
    @ViewBuilder
    private var passportSection: some View {
        let stats = passportStats
        if stats.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text("Passport").catalogueLabel()
                Text("Scan a bag and this fills with the countries you have opened.")
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } else {
            VStack(spacing: 0) {
                PassportCard(stats: stats, name: setup.name)
                    .surfaceCard(surfaces.passport.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                // TODO(stats): the full read of the archive, brief #11 §2.
                disabledSoonRow(title: "All coffee stats", systemImage: "chart.bar")
            }
        }
    }

    private var passportStats: PassportStats {
        PassportStats.make(
            cards: store.cards,
            looseBrews: looseBrews.brews,
            tastings: tastings.tastings,
            roasters: roasters.roasters
        )
    }

    // MARK: - My kit

    private var kitFold: some View {
        SettingsFold(title: "My kit", tag: kitTag, open: $openFold, id: .kit) {
            VStack(alignment: .leading, spacing: 24) {
                KitRail(
                    items: setup.equipment,
                    onEdit: { editing = $0 },
                    onAdd: { addingKind = $0 }
                )
                duplicatesRow
                filtersSection
                waterSection
                defaultsSection
                switchRow(
                    title: Copy.brewSounds,
                    fallback: Copy.brewSoundsDetail,
                    isOn: $brewSounds
                )
            }
        }
    }

    /// Said, and merged only on a yes.
    @ViewBuilder
    private var duplicatesRow: some View {
        let groups = setup.duplicateGroups
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(Copy.sameKit(groups.map(\.name)))
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
                Button(Copy.mergeDuplicates) { confirmMerge = true }
                    .catalogueLabel()
                    .frame(minHeight: 44)
            }
            .confirmationDialog(Copy.mergeDuplicates, isPresented: $confirmMerge, titleVisibility: .visible) {
                Button(Copy.mergeDuplicates) { mergeDuplicates() }
            } message: {
                Text(Copy.mergeDuplicatesDetail)
            }
        }
    }

    private func mergeDuplicates() {
        let moved = setup.mergeDuplicates()
        guard !moved.isEmpty else { return }
        for var card in store.cards {
            var changed = false
            for index in card.brews.indices {
                guard let brew = KitDuplicates.redirected(card.brews[index], moved) else { continue }
                card.brews[index] = brew
                changed = true
            }
            if changed { store.update(card) }
        }
        for brew in looseBrews.brews {
            if let moved = KitDuplicates.redirected(brew, moved) { looseBrews.save(moved) }
        }
        for recipe in recipes.recipes {
            if let moved = KitDuplicates.redirected(recipe, moved) { recipes.update(moved) }
        }
    }

    /// Filters and water stay under the kit for this lot. They are consumables
    /// rather than equipment, and if that grates in use they will earn their
    /// own fold — but not before being seen in place.
    private var kitTag: String {
        let pieces = setup.equipment.count
        guard pieces > 0 else { return "nothing yet" }
        var parts = [pieces == 1 ? "1 piece" : "\(pieces) pieces"]
        let defaults = methodsWithDefaults.count
        if defaults > 0 {
            parts.append(defaults == 1 ? "1 default" : "\(defaults) defaults")
        }
        return parts.joined(separator: " · ")
    }

    private var filtersSection: some View {
        SetupSection(
            title: "Filters",
            waiting: "The paper you actually own",
            isEmpty: setup.filterStock.isEmpty
        ) {
            VStack(spacing: 0) {
                ForEach(setup.filterStock) { stock in
                    FilterKitRow(stock: stock) { editingFilter = stock }
                }
                SetupAddRow(title: Copy.addAFilter) { isAddingFilter = true }
            }
        }
    }

    private var waterSection: some View {
        SetupSection(
            title: "Water",
            waiting: "98 % of the cup, and the one thing nobody logs",
            isEmpty: setup.waterProfiles.isEmpty
        ) {
            VStack(spacing: 0) {
                ForEach(setup.waterProfiles) { profile in
                    WaterKitRow(profile: profile) { editingWater = profile }
                }
                SetupAddRow(title: "Add water") { isAddingWater = true }
            }
        }
    }

    private var defaultsSection: some View {
        SetupSection(
            title: "Defaults",
            waiting: "Mark a grinder or brewer as default for a method",
            isEmpty: methodsWithDefaults.isEmpty
        ) {
            VStack(spacing: 11) {
                ForEach(methodsWithDefaults) { method in
                    let items = setup.defaults(for: method)
                    SetupRow(
                        title: method.label,
                        tag: items.map(\.displayName).joined(separator: " · ")
                    ) {
                        editing = items.first
                    }
                }
            }
        }
    }

    private var methodsWithDefaults: [BrewMethod] {
        BrewMethod.allCases.filter { !setup.defaults(for: $0).isEmpty }
    }

    private var displaySection: some View {
        SetupSection(title: "Display", waiting: "", isEmpty: false) {
            VStack(alignment: .leading, spacing: 10) {
                cyclingRow(
                    label: Copy.cards,
                    value: looks.global == .scan ? Copy.scans : Copy.kohiCards
                ) {
                    looks.global = looks.global == .scan ? .kohi : .scan
                }
                Text(Copy.kohiCardsSubtitle)
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)

                cyclingRow(
                    label: Copy.cardLayout,
                    value: looks.layout == .label ? Copy.layoutLabel : Copy.layoutFullBleed
                ) {
                    looks.layout = looks.layout == .label ? .fullBleed : .label
                }
                .padding(.top, 8)

                Button {
                    let cards = store.cards
                        .filter { ImageStore.shared.exists($0.id, kind: .flat) }
                        .map { (id: $0.id, roaster: $0.roaster) }
                    refresh.start(cards: cards, library: stamps)
                } label: {
                    HStack {
                        Text("Regenerate symbols")
                            .catalogueLabel()
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        if refresh.running {
                            ProgressView()
                        }
                    }
                }
                .buttonStyle(.plain)
                .disabled(refresh.running || cardsToMeasure == 0)

                Text(measureCaption)
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
            }
        }
    }

    private var cardsToMeasure: Int {
        store.cards.filter { ImageStore.shared.exists($0.id, kind: .flat) }.count
    }

    private var measureCaption: String {
        if refresh.running {
            return "\(refresh.completed) of \(refresh.total)"
        }
        let count = cardsToMeasure
        return count == 1 ? "1 card" : "\(count) cards"
    }

    /// A two-value choice as one row you tap to turn over, the way the colour
    /// row works in `path-panel`. Two chips side by side spent a line of the
    /// page saying that one of them was not chosen.
    private func cyclingRow(label: String, value: String, turn: @escaping () -> Void) -> some View {
        Button(action: turn) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(label).catalogueLabel()
                Spacer(minLength: 8)
                Text(value)
                    .font(Typography.value)
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(Motion.quick, value: value)
        .haptic(.step, trigger: value)
    }

    // MARK: - Calibration

    /// The converter and the setup walk are one subject: getting the equipment
    /// to agree with itself.
    private var calibrationFold: some View {
        SettingsFold(title: "Calibration", tag: calibrationTag, open: $openFold, id: .calibration) {
            VStack(alignment: .leading, spacing: 20) {
                grindSection
                Button { isShowingFlow = true } label: {
                    HStack {
                        Text("Set up again")
                            .font(Typography.value)
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(Palette.inkMuted)
                    }
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var calibrationTag: String {
        setup.calibrations.isEmpty ? "not calibrated" : "\(setup.calibrations.count) calibrated"
    }

    private var grindSection: some View {
        SetupSection(
            title: "Grind",
            waiting: "Add a grinder to convert settings between them",
            isEmpty: setup.grinders.isEmpty
        ) {
            VStack(spacing: 11) {
                if !setup.grinders.isEmpty {
                    SetupRow(
                        title: "Convert a setting",
                        detail: converterDetail,
                        tag: setup.calibrations.isEmpty
                            ? "no calibration yet"
                            : "\(setup.calibrations.count) calibrated"
                    ) {
                        isConverting = true
                    }
                }
            }
        }
    }

    private var converterDetail: String {
        guard setup.grinders.count >= 2 else {
            return "One grinder on file — a second makes this useful"
        }
        return setup.grinders.map(\.displayName).joined(separator: " ")
    }

    // MARK: - Intelligence

    /// Two neighbouring lists of the same shape were thirteen identical rows
    /// with nothing to tell them apart. One fold, and the product flags drop to
    /// a sub-label under the AI ones.
    private var intelligenceFold: some View {
        SettingsFold(title: "Intelligence", tag: intelligenceTag, open: $openFold, id: .intelligence) {
            VStack(alignment: .leading, spacing: 22) {
                experimentalSection
                flagsSection
            }
        }
    }

    private var intelligenceTag: String {
        let on = AIFeature.allCases.filter { flags.isOn($0) }.count
        return flags.isExperimentalEnabled ? "\(on) on · experimental" : "\(on) on"
    }

    // MARK: - Account & data

    private var accountFold: some View {
        SettingsFold(title: "Account & data", tag: accountTag, open: $openFold, id: .account) {
            VStack(alignment: .leading, spacing: 20) {
                if account.isAvailable { accountRow }
                importExportSection
            }
        }
    }

    private var accountTag: String {
        guard account.isAvailable else { return "on this phone only" }
        return account.isSignedIn ? "signed in" : "not signed in"
    }

    // MARK: - Test bench

    /// Last, and dimmed. Neither of these two survives the first release, and
    /// the page should say so rather than put them in the middle of it.
    private var benchFold: some View {
        SettingsFold(title: "Test bench", tag: "not shipping", open: $openFold, id: .bench, isMuted: true) {
            VStack(alignment: .leading, spacing: 22) {
                groundSection
                displaySection
                #if DEBUG
                developerSection
                #endif
            }
        }
    }

    /// The passport's ground, where a ground picker belongs. Both are in the
    /// app so the choice can be made with a phone in hand rather than argued.
    private var groundSection: some View {
        SetupSection(title: "Passport ground", waiting: "", isEmpty: false) {
            HStack(spacing: 8) {
                ForEach(Surface.Name.allCases) { name in
                    Button { surfaces.passport = name } label: {
                        CatalogueMark(text: name.label, isSelected: surfaces.passport == name)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    #if DEBUG
    private var developerSection: some View {
        SetupSection(title: "Developer", waiting: "", isEmpty: false) {
            VStack(alignment: .leading, spacing: 14) {
                Button("Run onboarding") { isShowingFlow = true }
                Button("Reset first-scan flag") { flow.resetFirstScanFlag() }
                Button("Reset kit") { confirmResetKit = true }
                Button("Reset scan spots") { ScanSpots.clear() }
                let dictations = DictationShelf.files()
                if !dictations.isEmpty {
                    ShareLink(items: dictations) {
                        Text("Share last dictations (\(dictations.count / 2))")
                    }
                }
            }
            .font(Typography.tag)
            .foregroundStyle(Palette.inkMuted)
        }
    }
    #endif

    private var importExportSection: some View {
        SetupSection(title: "Import & export", waiting: "", isEmpty: false) {
            VStack(spacing: 0) {
                // TODO(import): PRD §6.9, brief #3 §10.
                disabledSoonRow(
                    title: "Import from iBrewCoffee",
                    systemImage: "arrow.down.doc"
                )
                disabledSoonRow(
                    title: "Export my archive",
                    systemImage: "square.and.arrow.up"
                )
            }
        }
    }

    private func disabledSoonRow(title: String, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Palette.inkMuted)
            Text(title)
                .font(Typography.value)
                .foregroundStyle(Palette.ink)
            Spacer()
            Text("soon")
                .font(Typography.tag)
                .foregroundStyle(Palette.inkMuted)
        }
        .padding(.vertical, 11)
        .opacity(0.6)
        .allowsHitTesting(false)
    }

    private var flagsSection: some View {
        SetupSection(title: Copy.features, waiting: "", isEmpty: false) {
            VStack(alignment: .leading, spacing: 18) {
                ForEach(LotFlags.Feature.allCases) { feature in
                    flagRow(feature)
                }
            }
        }
    }

    private func flagRow(_ feature: LotFlags.Feature) -> some View {
        switchRow(
            title: feature.label,
            fallback: feature.fallback,
            isOn: Binding(
                get: { lotFlags.isOn(feature) },
                set: { on in
                    lotFlags.setOn(feature, on)
                    if feature == .flavorOrigin {
                        BrewDiagnosis.useFlavorOrigin = lotFlags.isOn(.flavorOrigin)
                    }
                }
            )
        )
    }

    /// The row is its own control. Everywhere else in the app a value is a rail
    /// or a switch you move; only the settings were still a word you tapped.
    /// The fallback sentence stays — it is the thing that says what is lost.
    private func switchRow(
        title: String,
        fallback: String,
        isOn: Binding<Bool>,
        isDisabled: Bool = false
    ) -> some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(Typography.value)
                    .foregroundStyle(Palette.ink)
                Text(fallback)
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            // A paused row keeps its switch, visible and dead, with the reason
            // written beside it — brief #10's affordance rule.
            LiquidToggle(isOn: isOn, label: title, height: 30)
                .disabled(isDisabled)
                .opacity(isDisabled ? 0.45 : 1)
        }
        .padding(.vertical, 4)
    }

    private var experimentalSection: some View {
        SetupSection(title: "Experimental AI", waiting: "", isEmpty: false) {
            VStack(alignment: .leading, spacing: 16) {
                switchRow(
                    title: "Experimental AI",
                    fallback: "Shows the features that are still being tried.",
                    isOn: Binding(
                        get: { flags.isExperimentalEnabled },
                        set: { flags.isExperimentalEnabled = $0 }
                    )
                )

                ForEach(AIFeature.allCases) { feature in
                    if (!feature.isExperimental || flags.isExperimentalEnabled),
                       !feature.isTesterOnly || TesterBuild.isTester {
                        featureRow(feature)
                    }
                }

                if let line = aiEvents.acceptanceLine {
                    HStack {
                        Text("Kept")
                            .font(Typography.value)
                            .foregroundStyle(Palette.ink)
                        Spacer()
                        Text(line)
                            .font(Typography.tag)
                            .foregroundStyle(Palette.inkMuted)
                    }
                }
            }
        }
    }

    private func featureRow(_ feature: AIFeature) -> some View {
        let paused = flags.reason(feature) == "Paused"
        return switchRow(
            title: feature.label,
            fallback: paused ? "Paused for everyone right now." : feature.fallback,
            isOn: Binding(
                get: { flags.isOn(feature) },
                set: { on in
                    guard !paused else { return }
                    flags.setOn(feature, on)
                }
            ),
            isDisabled: paused
        )
    }

    private var accountRow: some View {
        SetupSection(title: "Account", waiting: "", isEmpty: false) {
            Button { isShowingAccount = true } label: {
                HStack {
                    Text(account.isSignedIn ? "Signed in" : "Sign in")
                        .font(Typography.value)
                        .foregroundStyle(Palette.ink)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Palette.inkMuted)
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
    }
}

import SwiftUI

/// Name a sequence, edit its blocks — doses, times, masses — and pick a
/// template. The ratio is the pivot: the dose carries the water at the same
/// ratio, the water carries the ratio, and the parts of the split hold
/// while their grams follow.
struct StepBuilderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(SetupStore.self) private var setup
    @Environment(RecipeStore.self) private var recipes

    @State private var draft: Recipe
    var onSave: (Recipe) -> Void
    /// What the recipe becomes on Save: express when edited on the way to
    /// the timer, mine when created.
    private let saveAs: RecipeSource
    /// Create your recipe: the sheet also asks for the parameters a blank
    /// recipe has nowhere else to get.
    private let creating: Bool
    /// Adjust on a recipe of mine: the whole recipe is editable, as when it
    /// was created, and it keeps its source.
    private let adjusting: Bool
    /// From Recipes there is no brew to take the method from.
    private let asksMethod: Bool
    /// On the way to the timer: use the recipe for this brew without
    /// keeping it in Mine.
    private let onBrewOnce: ((Recipe) -> Void)?
    private let titleOverride: String?

    /// How the parts of the split are written. The same grams either way.
    private enum SplitUnit: String, CaseIterable, Identifiable, Equatable {
        case percent = "%"
        case grams = "g"
        var id: String { rawValue }
    }
    @State private var splitUnit: SplitUnit = .grams
    /// What the draft was under each dripper it has been.
    @State private var methods = MethodMemory()
    @State private var showsSplitAdvanced = false

    @State private var tapCount = 0
    /// The parts last written, held across total changes so rounding to the
    /// half gram never drifts them.
    @State private var shares: [Double]?
    /// The ratio a run of dose changes keeps, before rounding.
    @State private var heldRatio: Double?
    @State private var keyboardUp = false
    /// The counter being typed in, kept by Save even with the keyboard up.
    @State private var pendingEntry = PendingEntry()

    init(
        draft: Recipe,
        saveAs: RecipeSource = .express,
        creating: Bool = false,
        adjusting: Bool = false,
        asksMethod: Bool = false,
        onBrewOnce: ((Recipe) -> Void)? = nil,
        titleOverride: String? = nil,
        onSave: @escaping (Recipe) -> Void
    ) {
        var draft = draft
        draft.steps.removeAll { $0.action == .rinse }
        // The time used to be typed apart. The last step takes it as its end,
        // so one number is left and the steps give it.
        if let last = draft.steps.last, last.action.hasUntil, last.untilSeconds == nil,
           let seconds = draft.seconds, seconds > last.at {
            draft.steps[draft.steps.count - 1].untilSeconds = seconds
        }
        _draft = State(initialValue: draft)
        self.saveAs = saveAs
        self.creating = creating
        self.adjusting = adjusting
        self.asksMethod = asksMethod
        self.onBrewOnce = onBrewOnce
        self.titleOverride = titleOverride
        self.onSave = onSave
    }

    /// Create your recipe, ready to fill in, saved to Mine.
    static func creation(
        draft: Recipe,
        asksMethod: Bool = false,
        onBrewOnce: ((Recipe) -> Void)? = nil,
        onSave: @escaping (Recipe) -> Void
    ) -> StepBuilderSheet {
        StepBuilderSheet(draft: draft, saveAs: .mine, creating: true, asksMethod: asksMethod, onBrewOnce: onBrewOnce, onSave: onSave)
    }

    /// Edit a copy of someone else's recipe: created in Mine, titled as such.
    static func copying(draft: Recipe, onSave: @escaping (Recipe) -> Void) -> StepBuilderSheet {
        StepBuilderSheet(draft: draft, saveAs: .mine, creating: true, titleOverride: Copy.editACopy, onSave: onSave)
    }

    /// Edit on a recipe of mine, from the brew or from Recipes.
    static func adjusting(draft: Recipe, onSave: @escaping (Recipe) -> Void) -> StepBuilderSheet {
        StepBuilderSheet(draft: draft, saveAs: draft.source, adjusting: true, onSave: onSave)
    }

    private var editsEverything: Bool { creating || adjusting }

    private var countsBloom: Bool { draft.splitCountsBloom ?? true }

    private var title: String {
        if let titleOverride { return titleOverride }
        if creating { return Copy.createYourRecipe }
        return adjusting ? Copy.edit : "Steps"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    headerGroup
                    totalsGroup
                    if PourSplitEditing.showsSplit(draft) { splitGroup }
                    if editsEverything { parametersGroup }
                    stepsGroup
                }
                .padding(.horizontal, 26)
                .padding(.top, 16)
                .padding(.bottom, 44)
                .closesKeyboardOnTap()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !keyboardUp {
                    stepFooter
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 12)
                        .background(Palette.paper)
                        .overlay(alignment: .top) {
                            Rectangle().fill(Palette.hairline).frame(height: 1)
                        }
                        .transition(.opacity)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                keyboardUp = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                keyboardUp = false
            }
            .animation(Motion.snappy, value: keyboardUp)
            .scrollIndicators(.hidden)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                if onBrewOnce != nil {
                    ToolbarItem(placement: .primaryAction) {
                        Button(Copy.brewOnce) { brewOnce() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .fontWeight(.medium)
                }
            }
        }
        .tint(Palette.ink)
        .environment(\.pendingEntry, pendingEntry)
        .haptic(.tap, trigger: tapCount)
    }

    // MARK: - Header

    private var headerGroup: some View {
        FieldGroup(title: "Recipe") {
            TextRow(
                label: "Name",
                text: $draft.name,
                placeholder: "Name this recipe",
                presence: .useful
            )
            DictationField(text: $draft.name, vocabulary: { CoffeeLexicon.recipes(recipes.recipes) })
            if editsEverything {
                BrewerChoice(type: draft.brewerKind) { type in
                    tapCount += 1
                    pendingEntry.keep()
                    draft = methods.switching(draft, to: type)
                    shares = nil
                    heldRatio = nil
                }
            }
        }
    }

    /// Writing the ratio sets the water from the dose; the parts follow.
    private var ratioBinding: Binding<Double?> {
        Binding(
            get: { PourSplit.ratio(dose: draft.dose, water: RecipeScaling.liquid(of: draft)) },
            set: { ratio in
                holdShares()
                heldRatio = ratio
                draft = PourSplitEditing.settingRatio(ratio, on: draft, countsBloom: countsBloom, shares: shares)
            }
        )
    }

    /// The dose carries the water at the same ratio.
    private var doseBinding: Binding<Double?> {
        Binding(
            get: { draft.dose },
            set: { dose in
                holdShares()
                heldRatio = PourSplitEditing.heldRatio(heldRatio, dose: draft.dose, liquid: RecipeScaling.liquid(of: draft))
                draft = PourSplitEditing.settingDose(
                    dose,
                    on: draft,
                    countsBloom: countsBloom,
                    shares: shares,
                    ratio: heldRatio
                )
            }
        )
    }

    /// The parts as they are before a total moves, so a run of changes holds
    /// those and not what rounding made of them on the way.
    private func holdShares() {
        shares = PourSplitEditing.holding(shares, in: draft.steps, countsBloom: countsBloom) ?? shares
    }

    /// The water, or the shot out on an espresso. The ratio moves.
    private var liquidBinding: Binding<Double?> {
        Binding(
            get: { draft.method == .espresso ? draft.beverage : draft.water },
            set: { water in
                holdShares()
                draft = PourSplitEditing.settingWater(water, on: draft, countsBloom: countsBloom, shares: shares)
            }
        )
    }

    // MARK: - Split

    private var split: PourSplit.Split? {
        PourSplit.split(of: draft, countsBloom: countsBloom)
    }

    private var splitGroup: some View {
        FieldGroup(title: Copy.split) {
            RollingCounter(
                Copy.services,
                value: serviceCountBinding,
                range: NumberRange(
                    min: Double(PourSplit.serviceRange.lowerBound - bloomsCounted),
                    max: Double(PourSplit.serviceRange.upperBound - bloomsCounted),
                    step: 1,
                    decimals: 0,
                    default: 3
                ),
                labelWidth: 74
            )
            if split == nil {
                Text(Copy.addASecondPour)
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
            }
            if let split {
                if let bloom = split.bloom {
                    Text("Bloom \(GrindRange.number(bloom.grams)) g, outside the split")
                        .font(Typography.tag)
                        .foregroundStyle(Palette.inkMuted)
                }
                let percents = split.percents
                unitChips
                let names = StepNaming.titles(split.services.map(\.action))
                ForEach(Array(split.services.enumerated()), id: \.element.stepID) { index, service in
                    if splitUnit == .grams {
                        RollingCounter(
                            names[index],
                            value: gramsBinding(at: index),
                            range: .poured(service.grams),
                            unit: "g",
                            labelWidth: 74,
                            hint: "\(percents[index]) %"
                        )
                    } else {
                        RollingCounter(
                            names[index],
                            value: shareBinding(at: index),
                            range: .share,
                            unit: "%",
                            labelWidth: 74,
                            hint: "\(GrindRange.number(service.grams)) g"
                        )
                    }
                }
            }
            if draft.steps.contains(where: { $0.action == .bloom }) { splitAdvanced }
        }
    }

    /// Whether the bloom has a part of its own changes how the parts are
    /// read, never the water. It is a question for few recipes.
    @ViewBuilder
    private var splitAdvanced: some View {
        Button {
            tapCount += 1
            withAnimation(Motion.quick) { showsSplitAdvanced.toggle() }
        } label: {
            HStack(spacing: 8) {
                Text(Copy.advanced).catalogueLabel()
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(Palette.inkMuted)
                    .rotationEffect(.degrees(showsSplitAdvanced ? 90 : 0))
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showsSplitAdvanced ? "Open" : "Closed")
        if showsSplitAdvanced {
            HStack(spacing: 10) {
                Text(Copy.countTheBloom).catalogueLabel()
                Spacer(minLength: 0)
                LiquidToggle(isOn: countsBloomBinding, label: Copy.countTheBloom, height: 24)
            }
            .frame(minHeight: 44)
            Text(Copy.countTheBloomDetail)
                .font(Typography.tag)
                .foregroundStyle(Palette.inkMuted)
        }
    }

    /// The bloom is not a pour: "3" is a bloom and three pours. The parts
    /// may still count it as one of them.
    private var bloomsCounted: Int {
        split?.services.contains { $0.action == .bloom } == true ? 1 : 0
    }

    private var serviceCountBinding: Binding<Double?> {
        Binding(
            get: {
                if let split { return Double(split.services.count - bloomsCounted) }
                let pours = draft.steps.filter { PourSplit.carriesWater($0.action) && $0.action != .bloom }.count
                return pours > 0 ? Double(pours) : nil
            },
            set: { value in
                guard let value, let total = RecipeScaling.liquid(of: draft) else { return }
                // The bloom to come counts too: 2 is two pours, not a bloom and one.
                let blooms = countsBloom && PourSplit.opensWithBloom(draft.steps) ? 1 : 0
                let count = Int(value.rounded()) + blooms
                guard count != split?.services.count else { return }
                tapCount += 1
                draft.steps = PourSplit.restructuring(
                    draft.steps,
                    dose: draft.dose,
                    water: total,
                    count: count,
                    countsBloom: countsBloom,
                    targetTime: draft.seconds
                )
                shares = nil
            }
        )
    }

    private var countsBloomBinding: Binding<Bool> {
        Binding(
            get: { countsBloom },
            set: { draft.splitCountsBloom = $0 ? nil : false }
        )
    }

    private func shareBinding(at index: Int) -> Binding<Double?> {
        Binding(
            get: { split.map { Double($0.percents[index]) } },
            set: { value in
                guard let value, let split, let total = RecipeScaling.liquid(of: draft) else { return }
                let next = PourSplit.settingAny(share: value / 100, at: index, in: split.services.map(\.share))
                draft.steps = PourSplit.applying(shares: next, to: draft.steps, total: total, countsBloom: countsBloom)
                shares = next
            }
        )
    }

    /// The grams a service adds, written as its part of the water.
    private func gramsBinding(at index: Int) -> Binding<Double?> {
        Binding(
            get: { split?.services[safe: index]?.grams },
            set: { value in
                guard let value, let split, split.base > 0 else { return }
                shareBinding(at: index).wrappedValue = value / split.base * 100
            }
        )
    }

    // MARK: - Parameters

    private var parametersGroup: some View {
        FieldGroup(title: "Parameters") {
            RollingCounter("Temp", value: $draft.temperature, range: .temperature, unit: "°C", labelWidth: 74)
            RecipeGrindField(recipe: $draft)
            // Without steps nothing else says how long it takes.
            if draft.steps.isEmpty {
                FormField(label: "Time", labelWidth: 74, isEmpty: draft.seconds == nil) {
                    TimeField("Time", seconds: $draft.seconds)
                }
            }
        }
    }

    // MARK: - Totals

    private var totalsGroup: some View {
        FieldGroup(title: "Totals") {
            RollingCounter("Dose", value: doseBinding, range: .dose, unit: "g", labelWidth: 74)
            if draft.method == .espresso {
                RollingCounter("Out", value: liquidBinding, range: .beverage, unit: "g", labelWidth: 74)
            } else {
                RollingCounter("Water", value: liquidBinding, range: .water, unit: "g", labelWidth: 74)
            }
            if editsEverything {
                RollingCounter(Copy.ratioOneTo, value: ratioBinding, range: .ratio, labelWidth: 74)
            } else if let ratio = draft.ratioValue {
                HStack {
                    Text("Ratio").catalogueLabel().frame(width: 74, alignment: .leading)
                    Text("1:\(GrindRange.number(ratio))")
                        .font(Typography.value)
                        .foregroundStyle(Palette.inkMuted)
                }
            }
            if stepsNeedRescale {
                Button("Rescale steps to these totals") {
                    tapCount += 1
                    rescaleSteps()
                }
                .catalogueLabel()
            }
        }
    }

    /// Grams or percent, the same choice for the split and for the steps.
    private var unitChips: some View {
        ChipPicker(
            items: SplitUnit.allCases,
            label: \.rawValue,
            selection: Binding(get: { splitUnit }, set: { if let unit = $0 { splitUnit = unit } }),
            allowsDeselect: false,
            onPick: { tapCount += 1 }
        )
        .fixedSize()
    }

    // MARK: - Valve

    /// Offered on its own to who has a dripper with a valve, and kept in
    /// sight on a recipe that uses one.
    private var showsValve: Bool { offersValve || ValveTimeline.start(of: draft.steps) != nil }

    private var offersValve: Bool {
        guard draft.method != .espresso else { return false }
        return draft.brewerKind == .immersionSwitch
            || setup.equipment.contains { BrewKit.hasValve($0) }
    }

    private var valveStart: some View {
        FormField(label: "Valve at start", labelWidth: 110) {
            ChipPicker(
                items: [ValveState.closed, .open],
                label: { $0 == .open ? "Open" : "Closed" },
                selection: Binding(
                    get: { ValveTimeline.start(of: draft.steps) },
                    set: { draft.steps = ValveTimeline.starting($0, in: draft.steps) }
                ),
                onPick: { tapCount += 1 }
            )
        }
        .padding(.bottom, 14)
    }

    private func addValve(to index: Int) {
        guard draft.steps.indices.contains(index) else { return }
        tapCount += 1
        withAnimation(Motion.quick) {
            draft.steps = ValveTimeline.adding(to: index, in: draft.steps)
        }
    }

    @ViewBuilder
    private func valveRows(index: Int) -> some View {
        let step = draft.steps[index]
        ForEach(step.valves ?? []) { turn in
            // The start is said above the steps, once.
            if step.at + turn.after > 0 {
                HStack(spacing: 12) {
                    Button {
                        tapCount += 1
                        draft.steps = ValveTimeline.replacing(turn, with: ValveTurn(turn.state.other, after: turn.after), at: index, in: draft.steps)
                    } label: {
                        Label(turn.state.instruction, systemImage: turn.state == .open ? "lock.open" : "lock")
                            .font(Typography.value)
                            .foregroundStyle(Palette.ink)
                            .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Switches between open and close")
                    Text("at").catalogueLabel()
                    TimeField(turn.state.instruction, seconds: Binding<Int>(
                        get: { step.at + turn.after },
                        set: { draft.steps = ValveTimeline.moving(turn, of: index, to: $0, in: draft.steps) }
                    ))
                    Spacer(minLength: 0)
                    Button {
                        tapCount += 1
                        withAnimation(Motion.quick) {
                            draft.steps = ValveTimeline.replacing(turn, with: nil, at: index, in: draft.steps)
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.inkMuted)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove the valve change")
                }
            }
        }
    }

    // MARK: - Steps list

    private var stepsGroup: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                Text("Steps").catalogueLabel()
                Spacer(minLength: 12)
                if draft.steps.contains(where: \.action.acceptsMass) { unitChips }
            }
            .padding(.bottom, 14)

            if showsValve, !draft.steps.isEmpty { valveStart }

            if draft.steps.isEmpty {
                Text("No steps yet — add a pour or a step below.")
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
                    .padding(.bottom, 14)
            } else {
                // Steps with a timeline running between them.
                ForEach(Array(draft.steps.enumerated()), id: \.element.id) { index, step in
                    stepRow(step: step, index: index)
                    if index < draft.steps.count - 1 {
                        insertButton(after: index)
                    }
                }
            }

            addStepButtons
        }
    }

    // MARK: - Step row

    private func stepRow(step: RecipeStep, index: Int) -> some View {
        let isFirst = index == 0
        let isLast = index == draft.steps.count - 1
        let title = StepNaming.titles(for: draft.steps)[safe: index] ?? step.action.label

        return HStack(alignment: .top, spacing: 12) {
            // ── Timeline column ──────────────────────────────────────────
            VStack(spacing: 0) {
                // Top connector line (hidden on first step).
                Rectangle()
                    .fill(isFirst ? Color.clear : Palette.hairline)
                    .frame(width: 1, height: 18)

                // Step index badge.
                ZStack {
                    Circle()
                        .fill(Palette.ink)
                        .frame(width: 22, height: 22)
                    if let number = StepNaming.pourNumber(at: index, in: draft.steps) {
                        Text("\(number)")
                            .font(Typography.label)
                            .foregroundStyle(Palette.paper)
                    } else {
                        Image(systemName: step.action.symbol)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.paper)
                    }
                }

                // Bottom connector line (hidden on last step).
                Rectangle()
                    .fill(isLast ? Color.clear : Palette.hairline)
                    .frame(width: 1)
                    .frame(maxHeight: .infinity)
            }

            // ── Step card ────────────────────────────────────────────────
            VStack(alignment: .leading, spacing: 0) {
                // Card header: action name + move controls + delete X
                HStack(alignment: .center, spacing: 8) {
                    Text(title)
                        .font(Typography.value)
                        .foregroundStyle(Palette.ink)

                    Spacer(minLength: 4)

                    // Move up / down
                    if !isFirst {
                        Button {
                            tapCount += 1
                            edit { StepEditing.swapping(index - 1, in: $0) }
                        } label: {
                            Image(systemName: "chevron.up")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Palette.inkMuted)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    if !isLast {
                        Button {
                            tapCount += 1
                            edit { StepEditing.swapping(index, in: $0) }
                        } label: {
                            Image(systemName: "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Palette.inkMuted)
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    // Delete
                    Button {
                        tapCount += 1
                        withAnimation(Motion.quick) {
                            edit { StepEditing.removing(at: index, from: $0) }
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Palette.inkMuted)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                .padding(.top, 4)
                .padding(.bottom, 10)

                Rectangle().fill(Palette.hairline).frame(height: 1)
                    .padding(.bottom, 12)

                // ── Editable fields ──────────────────────────────────────
                stepFields(step: step, index: index)
                    .padding(.bottom, 16)
            }
        }
        // Extra space between step rows so the timeline flows comfortably.
        .padding(.bottom, isLast ? 0 : 4)
    }

    @ViewBuilder
    private func stepFields(step: RecipeStep, index: Int) -> some View {
        let stepBinding = Binding<RecipeStep>(
            get: { draft.steps[safe: index] ?? step },
            set: { draft.steps[safe: index] = $0 }
        )

        // Action picker
        FormField(label: "Action") {
            ChipPicker(
                items: mainActions + moreActions,
                label: \.label,
                selection: Binding(
                    get: { Optional(stepBinding.wrappedValue.action) },
                    set: { action in
                        guard let action else { return }
                        edit { StepEditing.settingAction(action, at: index, in: $0, water: RecipeScaling.liquid(of: draft)) }
                    }
                ),
                allowsDeselect: false,
                onPick: { tapCount += 1 }
            )
        }

        // What this step pours, then what the scale reads.
        if step.action.acceptsMass {
            pouredFields(step: step, index: index)
                .padding(.top, 8)
        }

        // Timing
        HStack(alignment: .top, spacing: 24) {
            VStack(alignment: .leading, spacing: 2) {
                Text("At").catalogueLabel()
                TimeField("Starts at", seconds: Binding<Int>(
                    get: { stepBinding.wrappedValue.at },
                    set: { at in edit { StepEditing.settingStart(at, at: index, in: $0) } }
                ))
            }
            if step.action.hasUntil {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Until").catalogueLabel()
                    TimeField("Ends at", seconds: Binding<Int?>(
                        get: { stepBinding.wrappedValue.untilSeconds },
                        set: { until in edit { StepEditing.settingUntil(until, at: index, in: $0) } }
                    ))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 8)

        if index < draft.steps.count { valveRows(index: index) }

        // Agitation
        if step.action == .pour || step.action == .bloom {
            FormField(label: "Agitation") {
                ChipPicker(
                    items: Array(Agitation.allCases),
                    label: \.label,
                    selection: Binding(
                        get: { stepBinding.wrappedValue.agitation },
                        set: { stepBinding.wrappedValue.agitation = $0 }
                    ),
                    allowsDeselect: true,
                    onPick: { tapCount += 1 }
                )
            }
            .padding(.top, 8)
        }

        // Note
        TextRow(
            label: "Note",
            text: Binding(
                get: { stepBinding.wrappedValue.note },
                set: { stepBinding.wrappedValue.note = $0 }
            ),
            placeholder: "optional",
            capitalization: .sentences
        )
        .padding(.top, 8)

        // Accessories for this step (Melodrip, Switch…)
        accessoryChips(stepBinding: stepBinding)
            .padding(.top, 8)
    }

    @ViewBuilder
    private func pouredFields(step: RecipeStep, index: Int) -> some View {
        let added = StepEditing.added(draft.steps)[safe: index] ?? nil
        let total = RecipeScaling.liquid(of: draft) ?? 0
        VStack(alignment: .leading, spacing: 4) {
            if splitUnit == .percent, total > 0 {
                RollingCounter(
                    draft.method == .espresso ? "Out" : "Pour",
                    value: Binding(
                        get: { added.map { ($0 / total * 100).rounded() } },
                        set: { value in
                            guard let value else { return }
                            edit { StepEditing.settingAdded(RecipeScaling.roundHalf(total * value / 100), at: index, in: $0) }
                        }
                    ),
                    range: .share,
                    unit: "%",
                    labelWidth: 74,
                    hint: added.map { "\(GrindRange.number($0)) g" }
                )
            } else {
                RollingCounter(
                    draft.method == .espresso ? "Out" : "Pour",
                    value: Binding(
                        get: { added ?? nil },
                        set: { value in
                            guard let value else { return }
                            edit { StepEditing.settingAdded(value, at: index, in: $0) }
                        }
                    ),
                    range: .poured(added),
                    unit: "g",
                    labelWidth: 74
                )
            }
            if draft.method != .espresso, let mass = step.targetMass {
                Text("\(GrindRange.number(mass)) g on the scale")
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
                    .monospacedDigit()
                    .padding(.leading, 86)
            }
        }
    }

    /// Multi-select chips for accessories attached to this step.
    @ViewBuilder
    private func accessoryChips(stepBinding: Binding<RecipeStep>) -> some View {
        let accessories = setup.accessories
        if !accessories.isEmpty {
            FormField(label: "Accessories") {
                ChipRail {
                    ForEach(accessories) { item in
                        let selected = stepBinding.wrappedValue.accessoryIDs.contains(item.id)
                        TagChip(text: item.displayName, isSelected: selected) {
                            tapCount += 1
                            if selected {
                                stepBinding.wrappedValue.accessoryIDs.removeAll { $0 == item.id }
                            } else {
                                stepBinding.wrappedValue.accessoryIDs.append(item.id)
                            }
                        }
                    }
                }
            }
        }
    }

    /// A step between two others, on the timeline between their badges.
    private func insertButton(after index: Int) -> some View {
        Menu {
            ForEach(mainActions, id: \.self) { insertItem($0, after: index) }
            if offersValve {
                Button("Valve") { addValve(to: index) }
            }
            Menu(Copy.moreActions) {
                ForEach(moreActions, id: \.self) { insertItem($0, after: index) }
                if !offersValve, draft.method != .espresso {
                    Button("Valve") { addValve(to: index) }
                }
            }
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Palette.inkMuted)
                .frame(width: 22, height: 22)
                .background(Palette.paper, in: Circle())
                .overlay(Circle().stroke(Palette.hairline, lineWidth: 1))
                .frame(width: 44, height: 30)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Insert a step after step \(index + 1)")
        .padding(.leading, -11)
    }

    private func insertItem(_ action: StepAction, after index: Int) -> some View {
        Button(action.label) {
            tapCount += 1
            withAnimation(Motion.quick) {
                edit { StepEditing.inserting(action, after: index, in: $0, water: RecipeScaling.liquid(of: draft)) }
            }
        }
    }

    // MARK: - Add buttons

    private var addStepButtons: some View {
        ChipRail {
            ForEach(mainActions, id: \.self) { action in
                addButton(action.label) { appendStep(action: action) }
            }
            if offersValve, !draft.steps.isEmpty {
                addButton("Valve") { addValve(to: valveTarget) }
            }
            Menu {
                ForEach(moreActions, id: \.self) { action in
                    Button(action.label) {
                        tapCount += 1
                        appendStep(action: action)
                    }
                }
                if !offersValve, draft.method != .espresso, !draft.steps.isEmpty {
                    Button("Valve") { addValve(to: valveTarget) }
                }
            } label: {
                addLabel(Copy.moreActions)
            }
        }
        .padding(.top, draft.steps.isEmpty ? 0 : 12)
    }

    private func addButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button {
            tapCount += 1
            action()
        } label: {
            addLabel(title)
        }
        .buttonStyle(.plain)
    }

    private func addLabel(_ title: String) -> some View {
        Label(title, systemImage: "plus")
            .font(Typography.label)
            .tracking(Typography.labelTracking)
            .textCase(.uppercase)
            .foregroundStyle(Palette.inkMuted)
            .frame(minHeight: 44)
            .padding(.trailing, 8)
            .contentShape(Rectangle())
    }

    /// The step the valve lands in from the row under the list: the last one
    /// that is not the drawdown. Its time can then be typed anywhere.
    private var valveTarget: Int {
        draft.steps.lastIndex { !StepEditing.isDrawdown($0) } ?? max(draft.steps.count - 1, 0)
    }

    private func appendStep(action: StepAction) {
        withAnimation(Motion.quick) {
            edit { StepEditing.appending(action, to: $0, water: RecipeScaling.liquid(of: draft)) }
        }
    }

    /// Every change to the list goes through here: a step touched is no
    /// longer the default one, and the time stays the end of the last.
    private func edit(_ change: ([RecipeStep]) -> [RecipeStep]) {
        let before = draft.steps
        var next = change(before)
        guard next != before else { return }
        for index in next.indices { next[index].derived = false }
        // A last step that has no end of its own keeps what was left after it.
        if let old = before.last, let new = next.last, old.id == new.id, !new.action.hasUntil,
           let seconds = draft.seconds {
            draft.seconds = max(seconds + new.at - old.at, new.at)
        }
        draft.steps = next
        draft.seconds = draft.totalSeconds
        shares = nil
    }

    // MARK: - Footer

    private var stepFooter: some View {
        let maxMass = lastPourMass ?? 0
        let target = RecipeScaling.liquid(of: draft) ?? 0

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(Copy.totalBrewTime).catalogueLabel()
                Spacer()
                Text("\(GrindRange.number(maxMass)) g · \(draft.timeLabel ?? "—")")
                    .font(Typography.value)
                    .foregroundStyle(Palette.ink)
                    .monospacedDigit()
            }

            // Warn when the sequence never reaches the declared total.
            if target > 0, maxMass < target - 1 {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 10, weight: .semibold))
                    Text("Steps reach \(GrindRange.number(maxMass)) g — target is \(GrindRange.number(target)) g")
                }
                .font(Typography.tag)
                .foregroundStyle(Palette.inkMuted)
            }
        }
    }

    // MARK: - Rescale

    /// The last pour, which is what the sequence should add up to.
    private var lastPourMass: Double? {
        draft.steps.compactMap(\.targetMass).max()
    }

    private var stepsNeedRescale: Bool {
        guard let target = RecipeScaling.liquid(of: draft), let last = lastPourMass
        else { return false }
        return abs(last - target) > 1
    }

    private func rescaleSteps() {
        guard let target = RecipeScaling.liquid(of: draft), let current = lastPourMass,
              current > 0
        else { return }
        let factor = target / current
        guard RecipeScaling.factorBounds.contains(factor) else { return }
        draft.steps = RecipeScaling.scalingSteps(draft.steps, by: factor)
    }

    // MARK: - Save

    /// This brew only: the recipe goes to the timer, not to Mine.
    private func brewOnce() {
        guard let onBrewOnce else { return }
        pendingEntry.keep()
        var once = finished(draft)
        once.source = .express
        onBrewOnce(once)
        dismiss()
    }

    private func finished(_ recipe: Recipe) -> Recipe {
        var recipe = recipe
        recipe.steps = PourSplit.inTimeOrder(recipe.steps)
        if recipe.name.trimmingCharacters(in: .whitespaces).isEmpty {
            recipe.name = Recipe.expressTitle(family: recipe.method.family)
        }
        recipe.evidence = .unverified
        return recipe.timedBySteps()
    }

    private func save() {
        pendingEntry.keep()
        draft = finished(draft)
        draft.source = saveAs
        onSave(draft)
        dismiss()
    }

    // MARK: - Helpers

    /// The few used on every recipe of this kind, one touch away.
    private var mainActions: [StepAction] { DefaultSequence.mainActions(for: draft.method) }

    /// The others, plus whatever a step already uses: editing an imported
    /// recipe must not silently drop its action.
    private var moreActions: [StepAction] {
        var actions = DefaultSequence.actions(for: draft.method).filter { $0 != .rinse }
        for step in draft.steps where !actions.contains(step.action) {
            actions.append(step.action)
        }
        return actions.filter { !mainActions.contains($0) }
    }
}

// MARK: - Safe subscript for array binding

private extension Array {
    subscript(safe index: Int) -> Element? {
        get { indices.contains(index) ? self[index] : nil }
        set {
            guard indices.contains(index), let value = newValue else { return }
            self[index] = value
        }
    }
}

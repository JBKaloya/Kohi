import SwiftUI

/// Dose and water for this cup. Temperature, grind, and equipment stay on the
/// recipe and the kit; they are not edited here.
struct BrewDialView: View {
    @Bindable var session: BrewSession
    var onBack: () -> Void
    var onClose: () -> Void
    var onBrewNow: () -> Void
    var onAlreadyBrewed: () -> Void

    @Environment(SetupStore.self) private var setup
    @State private var lift: CGFloat = 0
    @State private var resizeTask: Task<Void, Never>?
    @State private var editing: Recipe?
    @Environment(\.appEnvironment) private var appEnvironment

    var body: some View {
        ZStack {
            Palette.ink.ignoresSafeArea()
            VStack {
                Spacer()
                brewPreview
                    .padding(.bottom, 160)
            }
            StepFlow(
                step: session.progressIndex,
                total: session.progressTotal,
                question: Copy.howMuch,
                onBack: {
                    resizeNow()
                    onBack()
                },
                onClose: onClose,
                bottom: AnyView(brewBar),
                sheetLift: lift
            ) {
            VStack(alignment: .leading, spacing: 22) {
                if session.logsElsewhere {
                    Text(Copy.logWithoutTimerHint)
                        .font(Typography.body)
                        .foregroundStyle(Palette.ink)
                }
                if let applied = session.lastApplication {
                    AppliedFromLastBlock(
                        change: applied.change,
                        onKeep: { session.keepLastApplication() },
                        onUndo: { session.undoLastApplication() }
                    )
                }
                if let source = sourceLine {
                    Text(source)
                        .font(Typography.tag)
                        .foregroundStyle(Palette.inkMuted)
                }
                KitSummaryRow(session: session)
                parameters
                if !session.isLive { stepsSummary }
                if !session.logsElsewhere {
                    Text(Copy.logWithoutTimerHint)
                        .font(Typography.tag)
                        .foregroundStyle(Palette.inkMuted)
                }
            }
            .padding(.bottom, 24)
        }
        .onAppear {
            BrewTiming.didOpenHowMuch()
            BrewPrefill.ensureMatchingBrewer(on: &session.brew, setup: setup)
        }
        .onDisappear { resizeTask?.cancel() }
        .sheet(item: $editing) { recipe in
            StepBuilderSheet(draft: recipe) { edited in
                session.applyForThisBrew(edited)
                editing = nil
            }
            .appEnvironment(appEnvironment)
        }
        }
    }

    /// The swipe lives on the ink bar, and logging without the timer sits on
    /// that same bar: the swipe replaces the sheet's footer, so a control left
    /// up in the sheet scrolls out of reach.
    private var brewBar: some View {
        VStack(spacing: 0) {
            if !session.logsElsewhere {
                Button {
                    resizeNow()
                    onAlreadyBrewed()
                } label: {
                    Text(Copy.logWithoutTimer)
                        .catalogueLabel()
                        .foregroundStyle(Palette.paper)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.plain)
                .padding(.top, 8)
            }
            SwipeToStart(lift: $lift) {
                resizeNow()
                withAnimation(Motion.Lift.commit) { onBrewNow() }
            }
        }
        .background(Palette.ink)
    }

    private var brewPreview: some View {
        VStack(spacing: 8) {
            Text(sourceLine ?? "")
                .font(Typography.tag)
                .foregroundStyle(Palette.paper.opacity(0.55))
            RollingDigits(
                counts: RollMath.clockCounts(seconds: 0).counts,
                bases: RollMath.clockCounts(seconds: 0).bases,
                show: 3,
                separators: [1: ":"],
                cell: 48,
                fontSize: 40,
                color: Palette.paper
            )
        }
    }

    /// Written here as in the editor: the dose stays and the water follows.
    private var ratioRow: some View {
        RollingCounter(
            Copy.ratioOneTo,
            value: Binding(
                get: { session.ratio },
                set: { ratio in
                    session.set(ratio: ratio)
                    scheduleResize()
                }
            ),
            range: .ratio,
            placeholder: "—"
        )
    }

    /// Rinse comes from the paper and the brewer. Preheat and tare are the
    /// rest of what has to be true before the first pour. Nothing here is saved.
    private var prepItems: [String] {
        var items: [String] = []
        let brewer = session.brew.equipmentIDs
            .compactMap { setup.equipment(id: $0) }
            .first { BrewKit.isCupboard($0.kind) }
        let stock = session.brew.filterStockId.flatMap { setup.filterStock(id: $0) }
        if let brewer, let caption = RinseRule.caption(for: stock, brewer: brewer) {
            items.append(caption.prefix(1).uppercased() + caption.dropFirst())
        } else {
            items.append(Copy.rinseTheFilter)
        }
        items.append(Copy.preheatTheServer)
        items.append(Copy.tareTheScale)
        return items
    }

    private var sourceLine: String? {
        if session.isLive {
            return ([Copy.live] + [session.brew.method?.label].compactMap { $0 }).joined(separator: " · ")
        }
        let name = (session.recipe?.name ?? session.brew.recipeName)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let name, !name.isEmpty { return name }
        return session.brew.method?.label
    }

    /// What the timer will run, before it runs. A touch opens the editor for
    /// this brew only.
    @ViewBuilder
    private var stepsSummary: some View {
        let recipe = session.timerRecipe(in: setup)
        if !recipe.steps.isEmpty {
            Button {
                resizeNow()
                editing = session.timerRecipe(in: setup)
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(StepsSummary.headline(recipe)).catalogueLabel()
                        Spacer()
                        Text(Copy.adjustSteps).catalogueLabel()
                    }
                    .frame(minHeight: 34)
                    ForEach(StepsSummary.lines(recipe)) { line in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Text(line.time)
                                .font(Typography.tag)
                                .foregroundStyle(Palette.inkMuted)
                                .monospacedDigit()
                                .frame(width: 44, alignment: .leading)
                            Text(line.title)
                                .font(Typography.value)
                                .foregroundStyle(Palette.ink)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if let grams = line.grams {
                                Text(grams)
                                    .font(Typography.value)
                                    .foregroundStyle(Palette.ink)
                                    .monospacedDigit()
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edits the steps for this brew only")
        }
    }

    private var parameters: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let note = scaleNote {
                Text(note)
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
                if let scale = session.brew.waterScale, scale != 1,
                   RecipeScaling.factorBounds.contains(scale) {
                    Button("Reset") {
                        if let nominal = session.nominalRecipe {
                            session.brew.dose = nominal.dose
                            session.brew.water = nominal.water
                            session.brew.beverage = nominal.beverage
                            session.resizeRecipeToBrew()
                        }
                    }
                    .catalogueLabel()
                }
            }

            RollingCounter(
                Copy.coffeeDose,
                value: doseBinding,
                range: .dose,
                unit: "g",
                presence: .useful,
                hint: session.nominalRecipe?.dose.map { "Recipe \(GrindRange.number($0)) g" },
                style: .brew
            )

            ratioRow

            RollingCounter(
                session.brew.method == .espresso ? Copy.beverage : Copy.waterWeight,
                value: waterBinding,
                range: session.brew.method == .espresso ? .beverage : .water,
                unit: "g",
                presence: .useful,
                style: .brew
            )

            TickList(title: Copy.beforeYouPour, items: prepItems)

            if let label = rescaledLabel {
                Text(label)
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
            }

            if let cups = RecipeScaling.cupEstimateLabel(for: session.brew.water ?? session.brew.beverage) {
                Text(cups).catalogueLabel()
            }
        }
    }

    private var scaleNote: String? {
        guard let nominal = session.nominalRecipeLiquid,
              let live = RecipeScaling.liquid(of: session.brew),
              abs(live - nominal) > 1
        else { return nil }
        let factor = live / nominal
        if !RecipeScaling.factorBounds.contains(factor) {
            return Copy.tooFarFromRecipe
        }
        return "Scaled from \(GrindRange.number(nominal)) g → \(GrindRange.number(live)) g"
    }

    /// The dose carries the water at the same ratio, and the water resizes
    /// the recipe: 15 g to 10 g at 1:15 is 150 g, the parts unchanged.
    private var doseBinding: Binding<Double?> {
        Binding(
            get: { session.brew.dose },
            set: { dose in
                session.set(dose: dose)
                scheduleResize()
            }
        )
    }

    /// Water (or beverage out, on espresso). Writing it resizes the attached
    /// recipe through `BrewSession`, which owns the nominal baseline.
    private var waterBinding: Binding<Double?> {
        Binding(
            get: { session.brew.method == .espresso ? session.brew.beverage : session.brew.water },
            set: { liquid in
                session.set(liquid: liquid)
                scheduleResize()
            }
        )
    }

    /// A held key steps the number every few dozen milliseconds. The binding
    /// updates each step; the recipe resize waits until the finger pauses.
    private func scheduleResize() {
        resizeTask?.cancel()
        resizeTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(150))
            guard !Task.isCancelled else { return }
            resizeTask = nil
            session.resizeRecipeToBrew()
        }
    }

    /// Leaving within the pause above keeps the change instead of dropping it.
    private func resizeNow() {
        guard let pending = resizeTask else { return }
        pending.cancel()
        resizeTask = nil
        session.resizeRecipeToBrew()
    }

    /// Confirmation line, shown only when the sequence actually moved off the
    /// recipe as written.
    private var rescaledLabel: String? {
        guard session.recipe != nil,
              let nominal = session.nominalRecipeLiquid,
              let live = RecipeScaling.liquid(of: session.brew),
              abs(live - nominal) > 1
        else { return nil }
        return "Steps rescaled to \(GrindRange.number(live)) g"
    }
}

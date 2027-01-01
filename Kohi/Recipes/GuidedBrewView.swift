import Combine
import os
import SwiftUI
import UIKit

/// Hands a recipe, a coffee, and a draft brew to the guided timer.
struct GuidedSession: Identifiable {
    let id = UUID()
    let card: CoffeeCard
    let recipe: Recipe
    var brew: Brew
}

/// One block, one step. The clock moves on at the time the plan gives; a tap
/// moves on sooner, and Previous takes back a tap that was not meant. The mass
/// target interpolates through the pour so you can see where the scale should
/// be now.
struct GuidedBrewView: View {
    let card: CoffeeCard
    let recipe: Recipe
    @State var brew: Brew
    var voiceNote: BrewVoiceNote
    var equipment: [Equipment] = []
    /// No steps: a free clock, and the narration records what was done.
    var isLive: Bool = false
    var onFinish: (Brew) -> Void
    var onCancel: () -> Void
    /// Tests snapshot the first frame without starting the clock.
    var startsRunning: Bool = true
    var journeyStep: Int = 3
    var journeyTotal: Int = 5

    @State private var elapsed: TimeInterval = 0
    @State private var running = false
    @State private var start: Date?
    @State private var cancellable: AnyCancellable?
    @State private var index = 0
    /// A step gone back to. It waits for a tap: its time is already past.
    @State private var held: Int?
    /// When the step on screen began.
    @State private var stepStart = 0
    @State private var valveTrigger = 0
    @State private var sound = BrewSound()
    @State private var autoTask: Task<Void, Never>?
    @State private var stepTrigger = 0
    @State private var tickTrigger = 0
    @State private var appeared = true
    @State private var handedOff = false
    /// 3, 2, 1 before the clock. Nil once the brew is running.
    @State private var countdown: Int?
    @FocusState private var notesFocused: Bool

    private var steps: [RecipeStep] { recipe.steps }
    private var total: Int? { recipe.totalSeconds }

    var body: some View {
        ZStack {
            PourFill(
                fill: tideFill,
                showsTide: GuidedTarget.showsTide(brew.method ?? recipe.method),
                activeRing: GuidedTarget.showsRings(brew.method ?? recipe.method)
                    ? GuidedTarget.activeRing(steps: steps, index: index)
                    : nil
            )

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    StepBackButton(action: onCancel)
                    Spacer(minLength: 8)
                    StepProgress(step: journeyStep, total: journeyTotal)
                    rollingClock(size: 28)
                }
                .padding(.horizontal, 26)
                .padding(.top, 18)

                Spacer(minLength: 12)

                if isLive, countdown == nil {
                    liveBlock
                } else if isLive, let countdown {
                    Text("\(countdown)")
                        .font(Typography.number)
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { skipCountdown() }
                } else if steps.isEmpty {
                    finishedBlock
                } else if isFinished {
                    finishedBlock
                } else if let countdown {
                    VStack(spacing: 14) {
                        Text("\(countdown)")
                            .font(Typography.number)
                            .foregroundStyle(Palette.ink)
                        // The one thing to check before the water: a valve
                        // left the wrong way cannot be taken back.
                        if let start = ValveTimeline.start(of: steps) {
                            Text(start.label)
                                .font(Typography.value)
                                .foregroundStyle(Palette.ink)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                    .onTapGesture { skipCountdown() }
                } else {
                    currentBlock
                        .contentShape(Rectangle())
                        .onTapGesture { advance() }
                    voiceNoteRow
                        .padding(.horizontal, 26)
                        .padding(.top, 18)
                }

                Spacer()

                if !notesFocused {
                    HStack(spacing: 40) {
                        if canGoBack {
                            Button(Copy.previousStep) { goBack() }
                                .catalogueLabel()
                                .foregroundStyle(Palette.inkMuted)
                                .frame(minHeight: 44)
                        }
                        Button("Stop") {
                            stop(finish: true)
                        }
                        .catalogueLabel()
                        .frame(minHeight: 44)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 36)
                    .transition(.opacity)
                }
            }
        }
        .clipped()
        .background(Palette.paper.ignoresSafeArea())
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .animation(Motion.snappy, value: notesFocused)
        .fieldKeyboardClearance()
        .opacity(appeared ? 1 : 0)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
            seedPlan()
            sound.prepare()
            if startsRunning { beginCountdown() }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            autoTask?.cancel()
            cancellable?.cancel()
            running = false
            voiceNote.stop()
            sound.stop()
            BrewLiveActivity.end()
        }
        .haptic(.stepAdvance, trigger: stepTrigger)
        .haptic(.stepAdvance, trigger: valveTrigger)
        .haptic(.tick, trigger: tickTrigger)
        .onChange(of: voiceNote.isRecording) { _, _ in
            pushLiveActivity(force: true)
        }
        .onChange(of: Int(elapsed)) { _, value in
            tickTrigger = value
            pushLiveActivity()
        }
    }

    private var clock: String {
        let seconds = Int(elapsed)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private var isWait: Bool {
        guard index < steps.count else { return false }
        let action = steps[index].action
        return action == .wait || action == .steep || action == .drawdown
    }

    /// One direction: it rises while water goes in and holds while none does.
    private var tideFill: Double {
        GuidedTarget.fill(
            steps: steps,
            index: index,
            elapsed: elapsed,
            total: total,
            water: recipe.water ?? brew.water
        )
    }

    private var next: GuidedClock.Next? {
        GuidedClock.next(steps: steps, index: index, elapsed: elapsed, total: total)
    }

    /// The step is over and the next one is not due: a wait nobody wrote.
    private var isBetween: Bool {
        held != index && GuidedClock.isBetween(after: index, in: steps, elapsed: elapsed, total: total)
    }

    private var valve: ValveState? { ValveTimeline.state(of: steps, at: elapsed) }

    @ViewBuilder
    private var currentBlock: some View {
        let step = steps[index]
        VStack(alignment: .leading, spacing: 10) {
            Text(isBetween ? StepAction.wait.label : StepNaming.titles(for: steps)[index])
                .catalogueLabel()

            if isWait || isBetween {
                Text(isBetween ? StepAction.wait.imperative : step.action.imperative)
                    .font(Typography.number)
                    .foregroundStyle(Palette.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            } else if step.targetMass != nil, step.action == .pour || step.action == .bloom {
                pourTarget(for: step)
                if let agitation = step.agitation, agitation != .none {
                    Text("Agitation · \(agitation.label)")
                        .font(Typography.tag)
                        .foregroundStyle(Palette.inkMuted)
                }
            } else {
                Text(step.instruction)
                    .font(Typography.number)
                    .foregroundStyle(Palette.ink)
                    .minimumScaleFactor(0.6)
                    .lineLimit(2)
            }

            if !isBetween, let note = noteLine(for: step) {
                Text(note)
                    .font(Typography.value)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
            if !isBetween, let with = accessoryLine(for: step) {
                Text(with)
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
            }
            if let valve {
                Label(valve.label, systemImage: valve == .open ? "lock.open" : "lock")
                    .font(Typography.value)
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.opacity)
                    .animation(Motion.quick, value: valve)
            }
            if let next {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(GuidedClock.line(next, steps: steps))
                        .font(Typography.value)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                    // The place is kept, so the line does not move at 5.
                    let left = held == index ? nil : GuidedClock.countdown(to: next, elapsed: elapsed)
                    Text("\(left ?? 0)")
                        .font(Typography.number)
                        .foregroundStyle(Palette.ink)
                        .monospacedDigit()
                        .opacity(left == nil ? 0 : 1)
                        .accessibilityHidden(left == nil)
                }
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 26)
    }

    /// What this pour adds first, then what the scale reads.
    @ViewBuilder
    private func pourTarget(for step: RecipeStep) -> some View {
        let start = GuidedTarget.startMass(for: steps, at: index)
        let target = step.targetMass ?? start
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("+")
            rollingMass(max(target - start, 0), size: 34)
            Text("g")
        }
        .font(Typography.number)
        .foregroundStyle(Palette.ink)
        Text("\(Int(nowMass(for: step).rounded())) g now · to \(GrindRange.number(target)) g on the scale")
            .font(Typography.value)
            .foregroundStyle(Palette.inkMuted)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }

    /// What was written on the step. A step of your own already leads with it.
    private func noteLine(for step: RecipeStep) -> String? {
        let note = step.note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !note.isEmpty, step.action != .custom, note != step.action.label else { return nil }
        return note
    }

    private var liveBlock: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Copy.live)
                .catalogueLabel()
            rollingClock(size: 56)
            Text(voiceNote.state == .denied ? Copy.liveNoMicrophone : Copy.liveNoSteps)
                .font(Typography.value)
                .foregroundStyle(Palette.inkMuted)
            voiceNoteRow
                .padding(.top, 4)
        }
        .padding(.horizontal, 26)
    }

    private var finishedBlock: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(Copy.totalBrewTime)
                .catalogueLabel()
            rollingClock(size: 34)
            if let target = recipe.timeLabel {
                Text("target \(target)")
                    .font(Typography.tag)
                    .foregroundStyle(Palette.inkMuted)
            }
        }
        .padding(.horizontal, 26)
        .contentShape(Rectangle())
        .onTapGesture { stop(finish: true) }
        .onAppear {
            autoTask?.cancel()
            autoTask = Task {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled else { return }
                stop(finish: true)
            }
        }
    }

    private var isFinished: Bool {
        !steps.isEmpty && index >= steps.count
    }

    private func accessoryLine(for step: RecipeStep) -> String? {
        let names = step.accessoryIDs.compactMap { id in
            equipment.first { $0.id == id }?.displayName
        }
        guard !names.isEmpty else { return nil }
        return "with " + names.joined(separator: " · ")
    }

    private func nowMass(for step: RecipeStep, at time: Double? = nil) -> Double {
        let startMass = GuidedTarget.startMass(for: steps, at: index)
        let target = step.targetMass ?? startMass
        let startTime = Double(step.at)
        let endTime = GuidedTarget.targetTime(for: steps, at: index, total: total)
        return GuidedTarget.massNow(
            startMass: startMass,
            targetMass: target,
            startTime: startTime,
            targetTime: endTime,
            at: time ?? elapsed
        )
    }

    private func beginCountdown() {
        guard countdown == nil, !running else { return }
        countdown = 3
        tickTrigger += 1
        autoTask?.cancel()
        autoTask = Task {
            for value in [2, 1] {
                try? await Task.sleep(for: .seconds(1))
                guard !Task.isCancelled, countdown != nil else { return }
                countdown = value
                tickTrigger += 1
            }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled, countdown != nil else { return }
            countdown = nil
            startClock()
        }
    }

    private func skipCountdown() {
        autoTask?.cancel()
        countdown = nil
        if !running { startClock() }
    }

    private func startClock() {
        running = true
        let started = Date.now.addingTimeInterval(-elapsed)
        start = started
        BrewLiveActivity.start(
            card: card,
            recipe: recipe,
            brew: brew,
            index: index,
            elapsed: elapsed,
            startedAt: started,
            isRecording: voiceNote.isRecording
        )
        cancellable = Timer.publish(every: 0.1, on: .main, in: .common)
            .autoconnect()
            .sink { now in
                guard let start else { return }
                tick(to: now.timeIntervalSince(start))
            }
        if isLive, voiceNote.state == .idle, !voiceNote.hasFile {
            Task { await voiceNote.start(brewID: brew.id) }
        }
    }

    /// The clock moved. What the plan has gone past is recorded at the time
    /// the plan gave it, not at the tick that noticed.
    private func tick(to now: TimeInterval) {
        let before = elapsed
        elapsed = now
        guard !isLive, !isFinished, !steps.isEmpty else { return }
        for turn in ValveTimeline.turns(in: steps) where before < Double(turn.at) && now >= Double(turn.at) {
            valveTrigger += 1
        }
        if let cue = GuidedClock.cue(from: before, to: now, changes: GuidedClock.changes(steps: steps, total: total)) {
            sound.play(cue, recording: voiceNote.isRecording)
        }
        let passed = GuidedClock.passages(from: index, elapsed: now, steps: steps, total: total, held: held)
        for passage in passed {
            let end = max(passage.at, stepStart)
            moveOn(at: end, next: max(passage.next, end))
        }
    }

    /// A tap: this step is done now.
    private func advance() {
        guard running, !isFinished, index < steps.count else { return }
        moveOn(at: endNow, next: Int(elapsed))
    }

    /// When the step on screen ended: now, or at its own time once over.
    private var endNow: Int {
        isBetween ? max(Int(GuidedClock.end(of: index, in: steps, total: total)), stepStart) : Int(elapsed)
    }

    private func moveOn(at time: Int, next: Int) {
        recordCurrent(at: time)
        stepTrigger += 1
        stepStart = next
        held = nil
        withAnimation(Motion.quick) { index += 1 }
        if isFinished { brew.seconds = time }
        pushLiveActivity(force: true)
    }

    private var canGoBack: Bool {
        !isLive && running && index > 0 && !isFinished
    }

    /// Back to the step before, as if it had not been left.
    private func goBack() {
        guard canGoBack else { return }
        let last = brew.steps.popLast()
        stepStart = last?.began ?? steps[index - 1].at
        stepTrigger += 1
        withAnimation(Motion.quick) { index -= 1 }
        held = elapsed >= GuidedClock.handover(after: index, in: steps, total: total) ? index : nil
        pushLiveActivity(force: true)
    }

    private func recordCurrent(at time: Int, skipped: Bool = false) {
        guard index < steps.count else { return }
        let planned = steps[index]
        brew.steps.append(BrewStep(
            index: index,
            action: planned.action,
            at: time,
            mass: skipped ? nil : recordedMass(for: planned, at: time),
            targetAt: Int(GuidedTarget.targetTime(for: steps, at: index, total: total)),
            targetMass: planned.targetMass,
            note: planned.note,
            skipped: skipped,
            agitation: planned.agitation,
            startedAt: stepStart,
            valves: planned.valves
        ))
    }

    private func recordedMass(for planned: RecipeStep, at time: Int) -> Double? {
        planned.targetMass.map { _ in nowMass(for: planned, at: Double(time)) }
    }

    private func pushLiveActivity(force: Bool = false) {
        guard running, let start else { return }
        BrewLiveActivity.update(
            recipe: recipe,
            brew: brew,
            index: index,
            elapsed: elapsed,
            startedAt: start,
            force: force,
            isRecording: voiceNote.isRecording
        )
    }

    private func stop(finish: Bool) {
        guard !handedOff else { return }
        handedOff = true
        autoTask?.cancel()
        cancellable?.cancel()
        running = false
        // Left to the end, the brew lasted what the plan says, not the
        // second it stayed on screen after.
        if steps.isEmpty || index < steps.count { brew.seconds = Int(elapsed) }
        if index < steps.count {
            recordCurrent(at: endNow)
        }
        brew.actualSource = brew.actualSource == .none ? .timer : brew.actualSource
        if !isLive { brew.recipeName = brew.recipeName ?? recipe.name }
        brew.refreshPourRates()
        voiceNote.stop()
        BrewLiveActivity.end()
        if finish {
            onFinish(brew)
        } else {
            onCancel()
        }
    }

    private func seedPlan() {
        // The timer writes what is done. Steps carried in from an earlier
        // brew were a plan, and the timer's own used to land after them.
        if brew.actualSource == .none { brew.steps = [] }
        brew.plannedSteps = steps.enumerated().map { index, step in
            BrewStep(
                index: index,
                action: step.action,
                at: 0,
                targetAt: step.untilSeconds ?? step.at,
                targetMass: step.targetMass,
                note: step.note,
                agitation: step.agitation,
                valves: step.valves
            )
        }
        if brew.recipeName == nil, !isLive { brew.recipeName = recipe.name }
    }

    private var voiceNoteRow: some View {
        NarrationPill(note: voiceNote, brewID: brew.id, tone: .ink)
    }

    private func rollingClock(size: CGFloat) -> some View {
        let seconds = Int(elapsed)
        let clock = RollMath.clockCounts(seconds: seconds)
        return RollingDigits(
            counts: clock.counts,
            bases: clock.bases,
            show: seconds >= 600 ? 4 : 3,
            separators: [1: ":"],
            cell: size + 6,
            fontSize: size
        )
        .accessibilityLabel(self.clock)
    }

    private func rollingMass(_ mass: Double, size: CGFloat) -> some View {
        let scaled = Int(mass.rounded())
        return RollingDigits(
            counts: RollMath.counts(of: scaled, places: 4),
            bases: Array(repeating: 10, count: 4),
            show: RollMath.shownPlaces(scaled: scaled, decimals: 0, places: 4),
            cell: size + 4,
            fontSize: size
        )
    }
}

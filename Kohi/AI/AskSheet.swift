import SwiftUI

/// One question, one answer, its sources named underneath.
///
/// Not a chat: there is no thread, no history, no follow-up. A question about
/// extraction is answered and the sheet closes — turning this into a
/// conversation would make the app somewhere to talk about coffee rather than
/// somewhere to keep it.
struct AskSheet: View {
    @Environment(AIFlags.self) private var flags
    @Environment(AIEventLog.self) private var events
    @Environment(AIFeedbackStore.self) private var feedback
    @Environment(\.dismiss) private var dismiss

    var topic: String?
    /// What the sheet opens on, sent with the question: a comparison and its
    /// summary. Nil asks about coffee in general.
    var context: String?

    @State private var question = ""
    @State private var answer: Ask.Answer?
    @State private var isAsking = false
    @State private var failure: Ask.Failure?
    @FocusState private var isFocused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    field

                    if isAsking {
                        ShimmerBar()
                            .frame(height: 1)
                    }

                    if let answer { answerBlock(answer) }
                    if let failure { failureBlock(failure) }

                    if answer == nil, !isAsking, failure == nil { examples }
                }
                .padding(.horizontal, 26)
                .padding(.top, 18)
                .padding(.bottom, 44)
                .closesKeyboardOnTap()
            }
            .scrollIndicators(.hidden)
            .background(Palette.paper.ignoresSafeArea())
            .navigationTitle("Ask")
            .navigationBarTitleDisplayMode(.inline)
            .keyboardDoneButton()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
        }
        .tint(Palette.ink)
        .task { isFocused = true }
    }

    private var field: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 10) {
                TextField(Placeholders.text(.askQuestion), text: $question, axis: .vertical)
                    .font(Typography.body)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1...4)
                    .submitLabel(.send)
                    .focused($isFocused)
                    .onSubmit(ask)
                    .onChange(of: question) { _, value in
                        guard let sent = AskEntry.submitted(value) else { return }
                        question = sent
                        ask()
                    }

                Button(action: ask) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(canAsk ? Palette.ink : Palette.hairline)
                }
                .buttonStyle(.plain)
                .touchTarget()
                .disabled(!canAsk)
                .accessibilityLabel("Ask")
            }

            Rectangle().fill(Palette.hairline).frame(height: 1)

            #if DEBUG
            DictationField(text: $question, startsListeningForRepro: DebugHooks.askDictateRepro)
            #else
            DictationField(text: $question)
            #endif
        }
    }

    private var canAsk: Bool { question.trimmed != nil && !isAsking }

    private func answerBlock(_ answer: Ask.Answer) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            InsightBlock(
                title: "Answer",
                bodyText: answer.text,
                provenance: askProvenance(answer),
                isModel: true
            ) {
                if !answer.sources.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(answer.sources) { source in
                            Text("\(source.title) · \(source.source)")
                                .font(Typography.tag)
                                .foregroundStyle(Palette.inkMuted)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if flags.isOn(.aiFeedback) {
                AIFeedbackScale(eventID: answer.eventID, feature: .ask, store: feedback)
            }
        }
        .transition(.opacity)
    }

    private func askProvenance(_ answer: Ask.Answer) -> String {
        if !answer.isCovered, answer.tag == "general" {
            return "GENERAL COFFEE KNOWLEDGE"
        }
        if let first = answer.sources.first {
            return "SOURCE: \(first.source)"
        }
        return "SOURCE: KNOWLEDGE BASE"
    }

    private func failureBlock(_ failure: Ask.Failure) -> some View {
        Text(failure.message)
            .font(Typography.tag)
            .foregroundStyle(Palette.inkMuted)
    }

    /// What the base actually covers, so the first question is not a guess at
    /// the feature's boundaries.
    private var examples: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("It knows about").catalogueLabel()
            ForEach([
                "How grind size changes extraction",
                "What TDS and extraction yield mean",
                "Which water hardness suits filter coffee",
                "Why a coffee needs to rest after roasting",
            ], id: \.self) { example in
                Button(example) {
                    question = example
                    ask()
                }
                .font(Typography.body)
                .foregroundStyle(Palette.inkMuted)
                .multilineTextAlignment(.leading)
            }
        }
    }

    private func ask() {
        guard let text = question.trimmed, !isAsking else { return }
        isAsking = true
        failure = nil
        answer = nil
        Task {
            let result = await Ask.answer(to: text, topic: topic, context: context, flags: flags, events: events)
            withAnimation(Motion.snappy) {
                switch result {
                case .success(let value):
                    answer = value
                    failure = nil
                case .failure(let reason):
                    answer = nil
                    failure = reason
                }
                isAsking = false
            }
        }
    }
}

/// The question field grows to four lines, so Return would only start a new
/// one. Here it sends.
nonisolated enum AskEntry {
    /// The question without the Return just typed, or nil when no Return was typed.
    static func submitted(_ value: String) -> String? {
        guard value.contains("\n") else { return nil }
        return value.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
    }
}

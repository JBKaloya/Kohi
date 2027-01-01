import SwiftUI

/// Minutes and seconds as they are typed: digits only, filled from the right.
/// 4 5 is 0:45, 1 3 0 is 1:30, and 90 is a minute and a half.
nonisolated enum TimeText {
    /// 99:59 is the longest time a step or a brew is typed at.
    static let maxDigits = 4

    /// What is kept of the text of the field: its digits, without the zeros
    /// in front. A digit too many is ignored. Only zeros is 0:00, one digit.
    static func digits(in text: String) -> String {
        let all = text.compactMap { $0.wholeNumberValue }.map(String.init).joined()
        let trimmed = String(all.drop { $0 == "0" })
        if trimmed.isEmpty { return all.isEmpty ? "" : "0" }
        return String(trimmed.prefix(maxDigits))
    }

    /// The digits after a key. Deleting takes the last one off; anything else
    /// is read again whole, so replacing the selection starts over.
    static func digits(after text: String, from digits: String) -> String {
        let shown = typed(digits)
        if !shown.isEmpty, text == String(shown.dropLast()) { return String(digits.dropLast()) }
        return self.digits(in: text)
    }

    /// "45" reads 0:45 while it is being typed. 0:90 stays 0:90 until the
    /// field is left: turning it into 1:30 under the finger would move the
    /// digits still being typed.
    static func typed(_ digits: String) -> String {
        guard !digits.isEmpty else { return "" }
        let padded = String(repeating: "0", count: max(0, 3 - digits.count)) + digits
        return "\(padded.dropLast(2)):\(padded.suffix(2))"
    }

    static func seconds(_ digits: String) -> Int? {
        guard !digits.isEmpty else { return nil }
        let padded = String(repeating: "0", count: max(0, 3 - digits.count)) + digits
        guard let minutes = Int(padded.dropLast(2)), let seconds = Int(padded.suffix(2)) else { return nil }
        return minutes * 60 + seconds
    }

    static func string(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}

/// The only place a time is typed. A number pad, the digits fill from the
/// right, and what was there is selected so typing replaces it. The time is
/// written when the field is left, so a half-typed 1:3 never moves the steps
/// that follow it.
struct TimeField: View {
    @Binding var seconds: Int?
    /// Cleared, the time becomes none. Without it, the old one comes back.
    var clears = true
    var label = "Time"

    @Environment(\.pendingEntry) private var pendingEntry
    @State private var entryID = UUID()
    @State private var draft = ""
    @FocusState private var focused: Bool

    init(_ label: String, seconds: Binding<Int?>) {
        self.label = label
        _seconds = seconds
    }

    init(_ label: String, seconds: Binding<Int>) {
        self.label = label
        clears = false
        _seconds = Binding(
            get: { seconds.wrappedValue },
            set: { if let value = $0 { seconds.wrappedValue = value } }
        )
    }

    var body: some View {
        TextField("", text: text, prompt: Text("0:00").foregroundStyle(Palette.hairline))
            .formValue()
            .monospacedDigit()
            .lineLimit(1)
            .keyboardType(.numberPad)
            .focused($focused)
            .frame(minWidth: 56, minHeight: 34, alignment: .leading)
            .contentShape(Rectangle())
            .reportsFieldFocus(focused)
            .accessibilityLabel(label)
            .accessibilityValue(seconds.map(TimeText.string) ?? "Not set")
            .onChange(of: focused) { _, isFocused in
                if isFocused { begin() } else { commit() }
            }
            .onDisappear { (pendingEntry ?? .shared).end(entryID) }
    }

    private var text: Binding<String> {
        Binding(
            get: { focused ? TimeText.typed(draft) : seconds.map(TimeText.string) ?? "" },
            set: { if focused { draft = TimeText.digits(after: $0, from: draft) } }
        )
    }

    private func begin() {
        let pending = pendingEntry ?? .shared
        pending.keep()
        draft = seconds.map { TimeText.digits(in: TimeText.string($0)) } ?? ""
        pending.begin(entryID) { commit() }
        KeyboardChain.selectAllSoon()
    }

    private func commit() {
        (pendingEntry ?? .shared).end(entryID)
        let typed = TimeText.seconds(draft)
        if typed == nil, !clears { return }
        guard typed != seconds else { return }
        seconds = typed
    }
}

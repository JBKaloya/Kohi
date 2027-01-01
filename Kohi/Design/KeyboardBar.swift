import SwiftUI
import UIKit

/// The one bar above every keyboard: previous field, next field, Done.
///
/// A number pad has no Return, so Done is the only way out of it, and Next is
/// the only way to the following field without closing it first.
struct KeyboardBar: ToolbarContent {
    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .keyboard) {
            KeyboardMoveKey(direction: .previous)
            KeyboardMoveKey(direction: .next)
            Spacer()
            KeyboardDoneKey()
        }
    }
}

private struct KeyboardMoveKey: View {
    let direction: KeyboardChain.Direction

    var body: some View {
        Button {
            KeyboardChain.move(direction)
        } label: {
            Image(systemName: direction == .next ? "chevron.down" : "chevron.up")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(minWidth: 40, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(direction == .next ? "Next field" : "Previous field")
    }
}

/// Walks the fields of the screen in reading order.
///
/// The order is read off the screen rather than declared by each one: a field
/// added to a sheet is in the chain without anyone having to list it. Counters
/// and times are not text fields until they are opened, so they leave a
/// `KeyboardStop` where the field would be.
@MainActor
enum KeyboardChain {
    nonisolated enum Direction: Sendable { case previous, next }

    static func move(_ direction: Direction) {
        guard let window = keyWindow, let current = firstResponder(in: window) else { return }
        let root = container(of: current) ?? window
        let fields = stops(in: root).sorted { precedes(frame(of: $0), frame(of: $1)) }
        guard let index = fields.firstIndex(where: { $0 === current }),
              let target = neighbour(of: index, count: fields.count, direction)
        else {
            current.resignFirstResponder()
            return
        }
        let next = fields[target]
        reveal(next)
        if let stop = next as? KeyboardStopView {
            stop.open()
        } else {
            next.becomeFirstResponder()
        }
    }

    /// The field after the last one is none: Next closes the keyboard.
    nonisolated static func neighbour(of index: Int, count: Int, _ direction: Direction) -> Int? {
        let next = direction == .next ? index + 1 : index - 1
        return (0..<count).contains(next) ? next : nil
    }

    /// Top to bottom, then left to right for fields on the same line.
    nonisolated static func precedes(_ a: CGRect, _ b: CGRect) -> Bool {
        let sameLine = abs(a.midY - b.midY) < min(max(a.height, 1), max(b.height, 1)) / 2
        return sameLine ? a.minX < b.minX : a.midY < b.midY
    }

    /// The whole value is selected as the field opens, so typing replaces it.
    static func selectAllSoon() {
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(60))
            guard let window = keyWindow, let field = firstResponder(in: window) as? UITextField else { return }
            field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
            // Once the keyboard is up, the whole field clears its bar. Twice:
            // a slow rise leaves the first pass measuring a half-open keyboard.
            for _ in 0..<2 {
                try? await Task.sleep(for: .milliseconds(350))
                guard field.isFirstResponder else { return }
                reveal(field)
            }
        }
    }

    private static var keyWindow: UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)
    }

    private static func firstResponder(in view: UIView) -> UIView? {
        if view.isFirstResponder { return view }
        for child in view.subviews {
            if let found = firstResponder(in: child) { return found }
        }
        return nil
    }

    /// The presented screen the field is on. The one under a sheet keeps its
    /// fields in the window, and Next must not go there.
    private static func container(of view: UIView) -> UIView? {
        var responder: UIResponder? = view
        while let current = responder {
            if let controller = current as? UIViewController {
                var top = controller
                while let parent = top.parent { top = parent }
                return top.view
            }
            responder = current.next
        }
        return nil
    }

    private static func stops(in view: UIView) -> [UIView] {
        guard !view.isHidden, view.alpha > 0.01, view.isUserInteractionEnabled || view is KeyboardStopView else { return [] }
        if let stop = view as? KeyboardStopView { return stop.isAvailable ? [stop] : [] }
        if let field = view as? UITextField { return field.isEnabled ? [field] : [] }
        if let text = view as? UITextView { return text.isEditable ? [text] : [] }
        return view.subviews.flatMap(stops)
    }

    private static func frame(of view: UIView) -> CGRect {
        view.convert(view.bounds, to: nil)
    }

    private static func reveal(_ view: UIView) {
        var parent = view.superview
        while let current = parent {
            if let scroll = current as? UIScrollView, !(scroll is UITextView) {
                let rect = view.convert(view.bounds, to: scroll).insetBy(dx: 0, dy: -60)
                scroll.scrollRectToVisible(rect, animated: true)
                return
            }
            parent = current.superview
        }
    }
}

/// Marks where a field opens, for the keyboard bar's Previous and Next.
struct KeyboardStop: UIViewRepresentable {
    @Environment(\.isEnabled) private var isEnabled
    let open: () -> Void

    func makeUIView(context: Context) -> KeyboardStopView {
        let view = KeyboardStopView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: KeyboardStopView, context: Context) {
        view.open = open
        view.isAvailable = isEnabled
    }
}

final class KeyboardStopView: UIView {
    var open: () -> Void = {}
    var isAvailable = true
}

extension View {
    /// The keyboard rules every sheet outside `StepFlow` follows: the bar
    /// above the keys, and a scroll that closes them.
    func keyboardDoneButton() -> some View {
        toolbar { KeyboardBar() }
            .scrollDismissesKeyboard(.immediately)
    }

    /// SwiftUI only draws a keyboard toolbar inside a navigation stack. A flow
    /// presented on its own, with its own header, had the bar declared and
    /// never shown: How much?, It's done and a new tasting among them.
    /// Goes where the flow is presented.
    func hostsKeyboardBar() -> some View {
        NavigationStack {
            toolbar(.hidden, for: .navigationBar)
        }
    }
}

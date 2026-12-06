@testable import Kohi

/// What Return does with a note typed under In your cup, in this tree.
enum BeforeAfterTyping {
    static func add(_ text: String, to selection: [FlavorTag]) -> [FlavorTag] {
        FlavorEntry.adding(text, to: selection)
    }
}

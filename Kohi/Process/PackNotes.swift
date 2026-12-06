import Foundation

/// The notes printed on a pack, put together from more than one read.
nonisolated enum PackNotes {
    /// What is already there keeps its place; a read adds what it found
    /// after, in its own order. Nothing is removed or rewritten, so a note
    /// the brewer typed survives any scan. Two notes are the same when they
    /// read the same once normalised, or are the wheel's English and French
    /// names for one flavour ("Peach", "pêche"). Two words the wheel only
    /// files together ("Caramel", "Toffee") are both kept.
    static func merging(_ current: [String], with incoming: [String]) -> [String] {
        var seen = Set(current.map(key))
        var result = current
        for note in incoming {
            let value = note.trimmingCharacters(in: .whitespaces)
            guard !value.isEmpty, seen.insert(key(value)).inserted else { continue }
            result.append(value)
        }
        return result
    }

    /// One chip per printed note, in its printed words. A note that names a
    /// wheel flavour outright keeps its wheel id; every other one is custom.
    static func flavors(_ notes: [String]) -> [FlavorTag] {
        var seen = Set<String>()
        var tags: [FlavorTag] = []
        for note in notes {
            let value = note.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, seen.insert(key(value)).inserted else { continue }
            if let node = FlavorWheel.shared.matchLabel(value) {
                let printed = value == node.en ? nil : value
                tags.append(FlavorTag(id: node.id, custom: printed))
            } else {
                tags.append(FlavorTag(custom: value))
            }
        }
        return tags
    }

    static func key(_ note: String) -> String {
        if let node = FlavorWheel.shared.matchLabel(note) { return node.id }
        return FlavorMatcher.normalize(note)
    }
}

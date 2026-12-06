import SwiftUI

/// Hierarchical flavour picker: search, quick set, then the wheel by family.
struct FlavorPicker: View {
    @Binding var selection: [FlavorTag]
    var recent: [FlavorTag] = []
    /// What the pack announces. Shown in its own row above, so Quick leaves it out.
    var declared: [FlavorTag] = []
    /// Off when the caller lists the selection itself.
    var showsSummary = true

    @State private var query = ""
    @State private var showAll: Bool

    init(
        selection: Binding<[FlavorTag]>,
        recent: [FlavorTag] = [],
        declared: [FlavorTag] = [],
        showsSummary: Bool = true,
        opensAll: Bool = false
    ) {
        _selection = selection
        self.recent = recent
        self.declared = declared
        self.showsSummary = showsSummary
        _showAll = State(initialValue: opensAll)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsSummary, !selection.isEmpty {
                selected
            }

            TextField("Search flavours", text: $query)
                .font(Typography.value)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .onSubmit(commitQuery)

            if !query.isEmpty {
                results
            } else {
                quick
                all
            }
        }
    }

    private var selected: some View {
        let grouped = Dictionary(grouping: selection) { tag -> String in
            FlavorWheel.shared.node(id: tag.id)?.parent
                .flatMap { FlavorWheel.shared.node(id: $0) }
                .map { family(of: $0) } ?? "other"
        }
        let wheel = FlavorWheel.shared.families.flatMap { grouped[$0.id] ?? [] }
        let custom = grouped["other"] ?? []
        var line = AttributedString(wheel.map(\.displayName).joined(separator: " · "))
        line.foregroundColor = Palette.ink
        if !custom.isEmpty {
            var rest = AttributedString((wheel.isEmpty ? "" : " · ") + custom.map(\.displayName).joined(separator: " · "))
            rest.foregroundColor = Palette.inkMuted
            line += rest
        }
        return Text(line).font(Typography.tag)
    }

    private func family(of node: FlavorNode) -> String {
        var current = node
        while let parentID = current.parent, let parent = FlavorWheel.shared.node(id: parentID) {
            current = parent
        }
        return current.id
    }

    /// What you typed comes first, as typed. The wheel's matches follow, for
    /// when you meant one of them.
    private var results: some View {
        let typed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let matches = FlavorWheel.shared.nodes.filter { node in
            let q = typed.lowercased()
            return node.en.localizedCaseInsensitiveContains(q)
                || node.fr.localizedCaseInsensitiveContains(q)
                || node.synonyms.contains { $0.localizedCaseInsensitiveContains(q) }
                || node.id.contains(q)
        }
        return FlowLayout {
            if !typed.isEmpty, FlavorEntry.adding(typed, to: selection) != selection {
                TagChip(text: Copy.addNamed(typed)) {
                    withAnimation(Motion.quick) { commitQuery() }
                }
            }
            ForEach(matches) { node in
                chip(FlavorTag(id: node.id))
            }
        }
    }

    private var quick: some View {
        let tags = QuickFlavors.compose(
            recent: recent,
            standard: FlavorWheel.shared.quick.map { FlavorTag(id: $0.id) },
            declared: declared,
            selection: selection
        )
        return VStack(alignment: .leading, spacing: 10) {
            Text("Quick").catalogueLabel()
            FlowLayout {
                ForEach(tags) { tag in
                    chip(tag)
                }
            }
        }
    }

    private var all: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(Motion.quick) { showAll.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Text("All").catalogueLabel()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(Palette.inkMuted)
                        .rotationEffect(.degrees(showAll ? 90 : 0))
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            if showAll {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(FlavorWheel.shared.families) { family in
                        familyBlock(family)
                    }
                }
            }
        }
    }

    /// One family, flat: each group, then its flavours, all in view. A wider
    /// gap before a group is the only thing that tells groups apart.
    private func familyBlock(_ family: FlavorNode) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(family.en)
                .catalogueLabel()
            Rectangle().fill(Palette.hairline).frame(height: 1)
            FlowLayout {
                ForEach(FlavorFamilyLayout.entries(of: family.id)) { entry in
                    chip(FlavorTag(id: entry.id))
                        .padding(.leading, entry.opensGroup ? FlavorFamilyLayout.groupGap : 0)
                }
            }
        }
    }

    private func chip(_ tag: FlavorTag) -> some View {
        let selected = selection.contains { $0.id == tag.id }
        return TagChip(text: tag.displayName, isSelected: selected) {
            withAnimation(Motion.quick) {
                if selected {
                    selection.removeAll { $0.id == tag.id }
                } else {
                    selection.append(tag.unrated)
                }
            }
        }
    }

    private func commitQuery() {
        selection = FlavorEntry.adding(query, to: selection)
        query = ""
    }
}

/// A flavour typed by hand is kept in the words typed: "toffee" stays
/// toffee, never the wheel's Caramelized. There is no limit on how many.
nonisolated enum FlavorEntry {
    /// "bergamote, toffee" is two notes.
    static func tags(in text: String) -> [FlavorTag] {
        text.split(whereSeparator: { ",;\n".contains($0) })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { FlavorTag(custom: $0) }
    }

    /// Skips a note already there under the same words, whether it came from
    /// the wheel, the pack or the keyboard.
    static func adding(_ text: String, to selection: [FlavorTag]) -> [FlavorTag] {
        var result = selection
        var seen = Set(selection.map { FlavorMatcher.normalize($0.displayName) })
        for tag in tags(in: text) where seen.insert(FlavorMatcher.normalize(tag.displayName)).inserted {
            result.append(tag)
        }
        return result
    }
}

/// A family of the wheel on two levels: every group, each followed by its
/// flavours, nothing folded away.
nonisolated enum FlavorFamilyLayout {
    struct Entry: Identifiable, Equatable {
        let id: String
        /// A group that is not the first of its family: a wider gap before it.
        let opensGroup: Bool
    }

    static let groupGap: CGFloat = 6

    static func entries(of familyID: String, wheel: FlavorWheel = .shared) -> [Entry] {
        wheel.children(of: familyID).enumerated().flatMap { index, group in
            [Entry(id: group.id, opensGroup: index > 0)]
                + wheel.children(of: group.id).map { Entry(id: $0.id, opensGroup: false) }
        }
    }
}

/// The Quick row: your recent flavours, then the standard set, never what the
/// pack already shows. Capped, so the row stays a shortcut and search reaches
/// the rest of the wheel.
nonisolated enum QuickFlavors {
    static let cap = 12

    /// A ticked flavour beyond the cap is kept at the end: the summary above
    /// the picker is text, so this chip is the only way to untick it.
    static func compose(
        recent: [FlavorTag],
        standard: [FlavorTag],
        declared: [FlavorTag],
        selection: [FlavorTag],
        cap: Int = cap
    ) -> [FlavorTag] {
        var seen = Set(declared.map(\.id))
        let pool = (recent + standard).filter { seen.insert($0.id).inserted }
        let shown = Array(pool.prefix(cap))
        let shownIDs = Set(shown.map(\.id))
        let declaredIDs = Set(declared.map(\.id))
        var extraSeen = Set<String>()
        let ticked = selection.filter {
            !shownIDs.contains($0.id) && !declaredIDs.contains($0.id) && extraSeen.insert($0.id).inserted
        }
        return shown + ticked
    }
}

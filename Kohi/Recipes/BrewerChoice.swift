import SwiftUI

/// The family, then the dripper with its glyph, the ones of the kit first.
struct BrewerChoice: View {
    let type: BrewerType
    var onPick: (BrewerType) -> Void

    @Environment(SetupStore.self) private var setup

    private var family: RecipeFamily { RecipeFamily(type) }

    private var owned: [BrewerType: Equipment] {
        var out: [BrewerType: Equipment] = [:]
        for item in setup.equipment where BrewKit.isCupboard(item.kind) {
            guard let kind = BrewKit.inferredType(for: item), out[kind] == nil else { continue }
            out[kind] = item
        }
        return out
    }

    var body: some View {
        let owned = owned
        let kinds = Set(owned.keys)
        VStack(alignment: .leading, spacing: 14) {
            ChipRail {
                ForEach(RecipeFamily.allCases) { item in
                    TagChip(text: item.label, isSelected: item == family) {
                        guard item != family, let first = item.types(owned: kinds).first else { return }
                        onPick(first)
                    }
                }
            }
            let types = family.types(owned: kinds)
            if types.count > 1 {
                // All in sight up to four: one past the edge is never found.
                if types.count <= 4 {
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(types) { item in
                            dripper(item, name: owned[item]?.displayName)
                                .frame(maxWidth: .infinity)
                        }
                    }
                } else {
                    ScrollView(.horizontal) {
                        HStack(alignment: .top, spacing: 18) {
                            ForEach(types) { item in
                                dripper(item, name: owned[item]?.displayName)
                                    .frame(width: 72)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
    }

    private func dripper(_ item: BrewerType, name: String?) -> some View {
        let selected = item == type
        return Button { onPick(item) } label: {
            VStack(spacing: 6) {
                EquipmentGlyphView(glyph: item.glyph, size: 34, color: selected ? Palette.ink : Palette.inkMuted)
                Text(item.recipeLabel)
                    .font(Typography.tag)
                    .foregroundStyle(selected ? Palette.ink : Palette.inkMuted)
                if let name {
                    Text(name)
                        .font(Typography.tag)
                        .foregroundStyle(Palette.inkMuted)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
                Rectangle()
                    .fill(selected ? Palette.ink : Color.clear)
                    .frame(height: 1)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: 60, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel([item.recipeLabel, name].compactMap { $0 }.joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

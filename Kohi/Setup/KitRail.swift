import SwiftUI

/// The kit as a rail: one piece to a page, a segment apiece.
///
/// Bencho's `stories`, translated. **The adaptation that matters is that
/// nothing plays.** Their pages advance on their own after three seconds; a
/// setting must not, or the piece you were reading walks away while you read
/// it. The segmented bar is kept for what it says — where you are, how many
/// there are — and it times nothing. What is kept is the gesture: swipe, or
/// tap an edge.
///
/// No `TabView(.page)`. The rail lives inside the settings `ScrollView`, and
/// two scroll views argue over the same drag. An offset `HStack` and one
/// `DragGesture` do not.
struct KitRail: View {
    let items: [Equipment]
    var onEdit: (Equipment) -> Void
    var onAdd: (EquipmentKind) -> Void

    @State private var page = 0
    @State private var drag: CGFloat = 0

    @Environment(\.surface) private var surface

    /// Every piece, then the page that adds one. The add page is always last
    /// and always present: on an empty kit it is the only page, which is the
    /// honest state of an empty kit.
    private var pageCount: Int { items.count + 1 }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            segments
            GeometryReader { geometry in
                let width = geometry.size.width
                HStack(spacing: 0) {
                    ForEach(items) { item in
                        page(for: item).frame(width: width, alignment: .topLeading)
                    }
                    addPage.frame(width: width, alignment: .topLeading)
                }
                .offset(x: -CGFloat(page) * width + drag)
                .frame(width: width, alignment: .leading)
                // Without this the next page leans into this one: the stack is
                // three widths long and the frame only narrows its layout.
                .clipped()
                .contentShape(Rectangle())
                .gesture(swipe(width: width))
                .onTapGesture(coordinateSpace: .local) { point in
                    // A sixth of the width at either end, as a story does.
                    if point.x < width / 6 {
                        step(-1)
                    } else if point.x > width - width / 6 {
                        step(1)
                    }
                }
            }
            .frame(height: 118)
        }
        .onChange(of: items.count) { _, count in
            page = min(page, count)
        }
        .haptic(.tap, trigger: page)
    }

    // MARK: - The bar

    private var segments: some View {
        HStack(spacing: 4) {
            ForEach(0..<pageCount, id: \.self) { index in
                Capsule()
                    .fill(index == page ? surface.ink : surface.hairline)
                    .frame(height: 2)
                    .onTapGesture { withAnimation(Motion.snappy) { page = index } }
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Piece \(page + 1) of \(pageCount)")
    }

    // MARK: - A piece

    private func page(for item: Equipment) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                EquipmentGlyphView(
                    glyph: EquipmentGlyph.forKit(item),
                    size: 30,
                    color: item.isDefaultFor.isEmpty ? surface.inkMuted : surface.ink
                )
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.displayName)
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(surface.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                    if !detail(for: item).isEmpty {
                        Text(detail(for: item))
                            .font(Typography.tag)
                            .foregroundStyle(surface.inkMuted)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 8)
                Text(item.kind.label)
                    .catalogueLabel()
                    .multilineTextAlignment(.trailing)
            }

            Spacer(minLength: 0)

            HStack(spacing: 18) {
                Button("Edit") { onEdit(item) }
                    .catalogueLabel()
                    .foregroundStyle(surface.ink)
                if !item.isDefaultFor.isEmpty {
                    Text("Default for \(item.isDefaultFor.map(\.label).joined(separator: ", "))")
                        .font(Typography.tag)
                        .foregroundStyle(surface.inkMuted)
                        .lineLimit(1)
                }
            }
        }
        .padding(.vertical, 2)
    }

    private func detail(for item: Equipment) -> String {
        guard item.kind == .grinder else { return item.summary }
        var parts: [String] = []
        if let unit = item.adjustment?.unitLabel, !unit.isEmpty { parts.append(unit) }
        let ranges = item.ranges.map { "\($0.method.label) \($0.label)" }.joined(separator: " · ")
        if !ranges.isEmpty { parts.append(ranges) }
        return parts.joined(separator: " · ")
    }

    // MARK: - The last page

    /// Six *Add a …* rows were the most repeated pattern on the sheet, and all
    /// six talked about things that do not exist. They are one page now.
    private var addPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Add a piece").catalogueLabel()
            // A grid, not a `ChipRail`: a horizontal scroll inside the rail
            // would be a third thing competing for the same sideways drag.
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3),
                alignment: .leading,
                spacing: 10
            ) {
                ForEach(EquipmentKind.allCases) { kind in
                    Button { onAdd(kind) } label: {
                        CatalogueMark(text: kind.label, isSelected: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
            Text("Or from a photo — soon")
                .font(Typography.tag)
                .foregroundStyle(surface.inkMuted)
                .opacity(0.7)
        }
        .padding(.vertical, 2)
    }

    // MARK: - The gesture

    private func swipe(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 18)
            .onChanged { value in
                // Rubber at both ends, so the rail says where it stops.
                let raw = value.translation.width
                let past = (page == 0 && raw > 0) || (page == pageCount - 1 && raw < 0)
                drag = past ? raw * 0.35 : raw
            }
            .onEnded { value in
                let travelled = value.translation.width + value.predictedEndTranslation.width / 3
                let direction = travelled < -width / 4 ? 1 : (travelled > width / 4 ? -1 : 0)
                withAnimation(Motion.snappy) {
                    page = max(0, min(pageCount - 1, page + direction))
                    drag = 0
                }
            }
    }

    private func step(_ direction: Int) {
        withAnimation(Motion.snappy) {
            page = max(0, min(pageCount - 1, page + direction))
        }
    }
}

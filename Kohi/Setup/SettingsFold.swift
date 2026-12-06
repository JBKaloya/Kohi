import SwiftUI

/// A zone of settings that stays shut until asked.
///
/// Bencho's `pill-accordion`, translated rather than ported: the movement is
/// theirs, the body is Kohi's. Kohi has no pill — it has hairlines and
/// monospace labels — so the row **stays a hairline**, and what opens is a
/// **well** cut into the page rather than a card laid on top of it. A setting
/// is a notch in the paper. Their `+` / `×` becomes the 8-point chevron the
/// account row already uses, turned ninety degrees.
///
/// One fold at a time: `open` is a selection, not a flag, so opening the next
/// closes the last without either of them having to know about the other.
struct SettingsFold<ID: Hashable, Content: View>: View {
    let title: String

    /// What is inside, said on the closed row — the whole point of folding
    /// something is being able to leave it shut.
    var tag: String = ""

    @Binding var open: ID?
    let id: ID

    /// For the test bench: present, legible, and visibly not part of the app.
    var isMuted = false

    @ViewBuilder var content: () -> Content

    @Environment(\.surface) private var surface

    private var isOpen: Bool { open == id }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(Motion.unfold) { open = isOpen ? nil : id }
            } label: {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(title)
                        .catalogueLabel()
                    Spacer(minLength: 8)
                    if !tag.isEmpty {
                        Text(tag)
                            .font(Typography.tag)
                            .foregroundStyle(surface.inkMuted)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }
                    Image(systemName: "chevron.right")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(surface.inkMuted)
                        .rotationEffect(.degrees(isOpen ? 90 : 0))
                        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 1 }
                }
                .padding(.vertical, 14)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(isOpen ? "Collapse" : "Expand")

            Rectangle()
                .fill(surface.hairline)
                .frame(height: 1)

            if isOpen {
                content()
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(surface.well)
                    )
                    .padding(.top, 12)
                    .transition(Self.unfolding)
            }
        }
        .opacity(isMuted ? 0.62 : 1)
        .haptic(.tap, trigger: isOpen)
    }

    /// Opens from its own hairline — scaled down from the top edge and lifted,
    /// the numbers `Motion.Unfold` was written with. Closing only fades: paper
    /// that folds back as slowly as it opened reads as a mistake being undone.
    private static var unfolding: AnyTransition {
        .asymmetric(
            insertion: .scale(scale: Motion.Unfold.scaleY, anchor: .top)
                .combined(with: .offset(y: Motion.Unfold.lift))
                .combined(with: .opacity),
            removal: .opacity
        )
    }
}

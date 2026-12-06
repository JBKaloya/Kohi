import SwiftUI

/// The archive, as a document rather than a screen.
///
/// It sits at the top of the settings sheet and does what a passport does:
/// names its holder, shows where they have been, and carries a stamp for each
/// country. The four figures are the only numbers on it; the line underneath
/// is drawn fresh every time the sheet opens, which is the whole reason the
/// page is worth opening when nothing needs changing.
///
/// The ground comes from outside: mount it with `.surfaceCard(_:)` so it can
/// be laid on ink while the rest of the sheet stays on paper.
struct PassportCard: View {
    let stats: PassportStats

    /// Set once the name has been asked for. Without it the card titles itself
    /// on the archive instead, which is a true thing to say about a passport
    /// whose holder has not signed it.
    var name: String?

    /// The origin the globe is facing and the stamp row has lit. Nil until the
    /// first stamp is tapped, which leaves the globe to its own drift.
    @State private var focus: String?
    @State private var fact: PassportFact?

    /// Remembered so the same line is not drawn twice running. The id, not the
    /// index: the pool grows as the archive does.
    @AppStorage("passport.lastFact") private var lastFact = ""

    @Environment(\.surface) private var surface

    private var origins: [(iso: String, name: String, bags: Int)] { stats.topOrigins(7) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if !origins.isEmpty {
                stampRow
                    .padding(.top, 18)
            }
            figures
                .padding(.top, 20)
            if let fact {
                Text(fact.text)
                    .font(Typography.value)
                    .foregroundStyle(surface.inkMuted)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .task { drawFact() }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Passport")
                    .catalogueLabel()
                // No Angusta here. The settings sheet has no display title and
                // the card should not be the thing that gives it one.
                Text(title)
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(surface.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                if let since {
                    Text(since)
                        .font(Typography.tag)
                        .foregroundStyle(surface.inkMuted)
                }
            }
            Spacer(minLength: 8)
            CoffeeGlobe(
                pins: stats.bagsByOrigin.map { CoffeeGlobe.Pin(iso: $0.key, bags: $0.value) },
                focus: focus
            )
            .frame(width: 96, height: 96)
        }
    }

    private var title: String {
        if let name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        return stats.cups == 1 ? "1 coffee" : "\(stats.cups) coffees"
    }

    private var since: String? {
        guard let date = stats.since else { return nil }
        return "Open since \(date.formatted(.dateTime.month(.wide).year()))"
    }

    // MARK: - Stamps

    private var stampRow: some View {
        let most = origins.map(\.bags).max() ?? 1
        return ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(origins, id: \.iso) { origin in
                    Button {
                        // Tapping the lit stamp lets the globe go back to drifting.
                        focus = focus == origin.iso ? nil : origin.iso
                    } label: {
                        OriginStamp(
                            iso: origin.iso,
                            name: origin.name,
                            bags: origin.bags,
                            isActive: focus == origin.iso,
                            weight: most > 0 ? Double(origin.bags) / Double(most) : 1
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    // MARK: - Figures

    private var figures: some View {
        HStack(alignment: .top, spacing: 0) {
            figure("Cups", stats.cups, note: stats.cupsOutOfHome > 0 ? "\(stats.cupsOutOfHome) out" : nil)
            figure("Origins", stats.origins, note: "of \(stats.originsOnFile)")
            figure("Roasters", stats.roasters, note: stats.roasterCountries > 1 ? "\(stats.roasterCountries) countries" : nil)
            figure("Places", stats.places, note: stats.cities > 1 ? "\(stats.cities) cities" : nil)
        }
    }

    private func figure(_ label: String, _ value: Int, note: String?) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(value)")
                .font(.system(size: 21, weight: .semibold, design: .monospaced))
                .foregroundStyle(surface.ink)
                .contentTransition(.numericText())
            Text(label.uppercased())
                .font(Typography.tag)
                .foregroundStyle(surface.inkMuted)
            Text(note ?? " ")
                .font(.system(size: 10, weight: .regular, design: .monospaced))
                .foregroundStyle(surface.inkMuted.opacity(0.7))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement()
        .accessibilityLabel("\(value) \(label)")
    }

    private func drawFact() {
        let pool = PassportFacts.pool(stats)
        guard let drawn = PassportFacts.draw(from: pool, avoiding: lastFact.isEmpty ? nil : lastFact) else {
            fact = nil
            return
        }
        fact = drawn
        lastFact = drawn.id
    }
}

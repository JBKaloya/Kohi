import SwiftUI
import Testing

@testable import Kohi

/// Brief #11 §2 — the passport, on both grounds.
///
/// The globe opens on 38° east and only starts drifting once it is on screen,
/// so the disc these frames catch is the opening pose every run. The fact line
/// is drawn at random and lands after the frame is taken, so it is not part of
/// the contract — these pin the card, the stamps and the four figures.
@MainActor
@Suite struct PassportSnapshotTests {
    static let epoch = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2025, month: 9, day: 14, hour: 9))!

    static var stats: PassportStats {
        let shelf: [(String, String, Int)] = [
            ("Ethiopia", "Coffee Collective", 7),
            ("Colombia", "La Cabra", 5),
            ("Kenya", "Tim Wendelboe", 4),
            ("Guatemala", "Belleville", 3),
            ("Brazil", "Lomi", 2),
            ("Indonesia", "April", 2),
            ("Rwanda", "Gardelli", 1),
        ]
        let cards = shelf.flatMap { country, roaster, bags in
            (0..<bags).map { index in
                CoffeeCard(
                    name: country,
                    roaster: roaster,
                    country: country,
                    brews: (0..<2).map { _ in
                        Brew(date: epoch, method: index.isMultiple(of: 2) ? .v60 : .espresso, dose: 15, water: 250)
                    },
                    createdAt: epoch
                )
            }
        }
        let places = ["Café Lomi", "Ten Belles", "KB CaféShop", "Substance"]
        return PassportStats.make(
            cards: cards,
            tastings: places.enumerated().map { index, name in
                Tasting(
                    date: epoch,
                    context: .out(
                        place: Place(
                            name: name, address: "", latitude: 48.8 + Double(index) / 100,
                            longitude: 2.3, city: "Paris"
                        ),
                        placeID: name
                    )
                )
            }
        )
    }

    private func card(_ ground: Surface, name: String?) -> some View {
        PassportCard(stats: Self.stats, name: name)
            .surfaceCard(ground)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal, 26)
            .padding(.vertical, 20)
    }

    @Test func thePassportOnInk() {
        SnapshotSupport.image(of: card(.ink, name: "Jean-Baptiste"), height: 330)
    }

    @Test func thePassportOnPaper() {
        SnapshotSupport.image(of: card(.paper, name: "Jean-Baptiste"), height: 330)
    }

    /// Unsigned, the card titles itself on the archive instead.
    @Test func aPassportNobodyHasSignedYet() {
        SnapshotSupport.image(of: card(.ink, name: nil), height: 330)
    }
}

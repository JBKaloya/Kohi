import CoreGraphics
import Foundation
import SwiftUI
import Testing

@testable import Kohi

/// Brief #11 §2 — the passport reads the archive, and only says true things.
@Suite struct PassportStatsTests {
    static let epoch = Calendar(identifier: .gregorian)
        .date(from: DateComponents(year: 2026, month: 3, day: 8, hour: 9))!

    /// A Sunday, so the weekday fact has something to name.
    static func brew(_ method: BrewMethod = .v60, daysAfterEpoch: Int = 0) -> Brew {
        Brew(
            date: epoch.addingTimeInterval(Double(daysAfterEpoch) * 86_400),
            method: method,
            dose: 15,
            water: 250
        )
    }

    static func card(_ country: String, roaster: String = "", bags: Int = 1, brews: [Brew] = []) -> [CoffeeCard] {
        (0..<bags).map { _ in
            CoffeeCard(name: "Lot", roaster: roaster, country: country, brews: brews, createdAt: epoch)
        }
    }

    @Test func anEmptyArchiveHasNothingToSay() {
        let stats = PassportStats.make(cards: [])
        #expect(stats.isEmpty)
        #expect(stats.cups == 0)
        #expect(stats.since == nil)
        #expect(PassportFacts.pool(stats).isEmpty)
    }

    @Test func cupsCountBrewsOnCardsLooseBrewsAndCupsDrunkOut() {
        let stats = PassportStats.make(
            cards: Self.card("Ethiopia", brews: [Self.brew(), Self.brew()]),
            looseBrews: [Self.brew()],
            tastings: [Tasting(context: .out(place: Place(name: "Lomi", address: "", latitude: 1, longitude: 1), placeID: "lomi"))]
        )
        #expect(stats.cups == 4)
        #expect(stats.cupsOutOfHome == 1)
    }

    /// Two bags of the same country are one origin, because the stamp is keyed
    /// on the code and a passport cannot hold the same country twice. A stray
    /// space does not make a second one.
    @Test func originsAreCountedByCodeNotByBag() {
        let stats = PassportStats.make(
            cards: Self.card("Ethiopia") + Self.card("Ethiopia ") + Self.card("Kenya")
        )
        #expect(stats.origins == 2)
        #expect(stats.bagsByOrigin == ["et": 2, "ke": 1])
        #expect(stats.originsOnFile == OriginCode.allCodes.count)
    }

    /// `OriginCode` hands back "ET"; the stamps and the globe both look the
    /// code up folded, so the passport has to fold it once on the way in.
    @Test func everyCodeIsFoldedOnTheWayIn() {
        let stats = PassportStats.make(cards: Self.card("Sumatra"))
        #expect(stats.bagsByOrigin.keys.first == "id")
        #expect(OriginAtlas.place(stats.bagsByOrigin.keys.first ?? "") != nil)
    }

    /// A country the catalogue has never heard of has no stamp, so it is not
    /// counted against the catalogue either.
    @Test func acountryOffTheCatalogueIsNotAnOrigin() {
        let stats = PassportStats.make(cards: Self.card("Atlantis"))
        #expect(stats.origins == 0)
        #expect(stats.bagsByOrigin.isEmpty)
    }

    @Test func theStampRowIsOrderedByBagsAndTiesDoNotReshuffle() {
        let stats = PassportStats.make(
            cards: Self.card("Ethiopia", bags: 3) + Self.card("Kenya") + Self.card("Brazil")
        )
        let top = stats.topOrigins(7)
        #expect(top.map(\.iso) == ["et", "br", "ke"])
        #expect(top[0].bags == 3)
        // Same input, same order — the row cannot differ between two openings.
        #expect(stats.topOrigins(7).map(\.iso) == top.map(\.iso))
    }

    @Test func theStampRowStopsAtTheLimit() {
        let cards = ["Ethiopia", "Kenya", "Brazil", "Colombia", "Peru", "Rwanda", "Burundi", "Mexico"]
            .flatMap { Self.card($0) }
        #expect(PassportStats.make(cards: cards).topOrigins(7).count == 7)
    }

    @Test func onlyRoastersLinkedToACardCanBePlacedOnAMap() {
        let coffee = Roaster(name: "Coffee Collective", country: "Denmark")
        let other = Roaster(name: "Tim Wendelboe", country: "Norway")
        var card = Self.card("Ethiopia", roaster: "Coffee Collective")[0]
        card.roasterId = coffee.id
        let stats = PassportStats.make(
            cards: [card] + Self.card("Kenya", roaster: "La Cabra"),
            roasters: [coffee, other]
        )
        #expect(stats.roasters == 2)
        // La Cabra is on a card but not on file; Wendelboe is on file but on no
        // card. Neither puts a country on the passport.
        #expect(stats.roasterCountries == 1)
    }

    @Test func twoVisitsToOneVenueAreOneplace() {
        let lomi = Place(name: "Café Lomi", address: "", latitude: 48.89, longitude: 2.35, city: "Paris")
        let stats = PassportStats.make(
            cards: [],
            tastings: [
                Tasting(date: Self.epoch, context: .out(place: lomi, placeID: "lomi")),
                Tasting(date: Self.epoch.addingTimeInterval(86_400), context: .out(place: lomi, placeID: "lomi")),
            ]
        )
        #expect(stats.places == 1)
        #expect(stats.cities == 1)
        #expect(stats.mostRevisited?.name == "Café Lomi")
        #expect(stats.mostRevisited?.visits == 2)
    }

    @Test func theArchiveOpensOnTheOldestThingInIt() {
        let stats = PassportStats.make(
            cards: Self.card("Ethiopia"),
            looseBrews: [Self.brew(daysAfterEpoch: -30)]
        )
        #expect(stats.since == Self.epoch.addingTimeInterval(-30 * 86_400))
    }
}

@Suite struct PassportFactsTests {
    /// Enough of an archive that every fact has its data.
    static var full: PassportStats {
        PassportStats.make(
            cards: PassportStatsTests.card("Ethiopia", roaster: "A", bags: 6, brews: (0..<3).map { _ in PassportStatsTests.brew() })
                + PassportStatsTests.card("Kenya", roaster: "B", bags: 2, brews: (0..<2).map { _ in PassportStatsTests.brew(.espresso) })
                + PassportStatsTests.card("Brazil", roaster: "C", bags: 2),
            tastings: [
                Tasting(context: .out(place: Place(name: "Lomi", address: "", latitude: 1, longitude: 1), placeID: "a")),
                Tasting(context: .out(place: Place(name: "Ten Belles", address: "", latitude: 2, longitude: 2), placeID: "b")),
                Tasting(context: .out(place: Place(name: "KB", address: "", latitude: 3, longitude: 3), placeID: "c")),
            ]
        )
    }

    @Test func aFullArchiveHasSeveralThingsToSayAndNoneOfThemHasAHoleInIt() {
        let facts = PassportFacts.pool(Self.full)
        #expect(facts.count >= 4)
        for fact in facts {
            #expect(!fact.text.isEmpty)
            #expect(fact.text.hasSuffix("."))
            // A gap where a figure or a name should have been.
            #expect(!fact.text.contains("  "))
            #expect(!fact.text.contains(" 0 "))
            #expect(!fact.text.contains("0 %."))
            #expect(!fact.text.contains("nil"))
        }
    }

    /// Ids, not indices: the pool grows with the archive, so a remembered
    /// index would start pointing at a different line.
    @Test func everyFactIsIdentifiedBySomethingStable() {
        let ids = PassportFacts.pool(Self.full).map(\.id)
        #expect(Set(ids).count == ids.count)
        #expect(PassportFacts.pool(Self.full).map(\.id) == ids)
    }

    @Test func oneOriginIsNotAShelfToLead() {
        let stats = PassportStats.make(cards: PassportStatsTests.card("Ethiopia", bags: 4))
        #expect(!PassportFacts.pool(stats).contains { $0.id == "shelf-leader" })
    }

    @Test func threeBrewsAreNotAHabit() {
        let stats = PassportStats.make(
            cards: PassportStatsTests.card("Ethiopia", brews: (0..<3).map { _ in PassportStatsTests.brew() })
        )
        #expect(!PassportFacts.pool(stats).contains { $0.id == "weekday" })
        #expect(!PassportFacts.pool(stats).contains { $0.id == "method-share" })
    }

    @Test func aCompleteBeltHasNothingLeftToChase() {
        var stats = Self.full
        stats = PassportStats(
            cups: stats.cups,
            cupsOutOfHome: stats.cupsOutOfHome,
            origins: stats.originsOnFile,
            originsOnFile: stats.originsOnFile,
            roasters: stats.roasters,
            roasterCountries: stats.roasterCountries,
            places: stats.places,
            cities: stats.cities,
            bagsByOrigin: stats.bagsByOrigin,
            originNames: stats.originNames,
            cupsByMethod: stats.cupsByMethod,
            cupsByWeekday: stats.cupsByWeekday,
            mostRevisited: stats.mostRevisited,
            since: stats.since
        )
        #expect(!PassportFacts.pool(stats).contains { $0.id == "belt" })
        #expect(PassportFacts.pool(Self.full).contains { $0.id == "belt" })
    }

    @Test func theDrawNeverRepeatsTheLineJustShown() {
        let pool = PassportFacts.pool(Self.full)
        var generator = SystemRandomNumberGenerator()
        for fact in pool {
            for _ in 0..<40 {
                let next = PassportFacts.draw(from: pool, avoiding: fact.id, using: &generator)
                #expect(next?.id != fact.id)
            }
        }
    }

    /// With one thing to say, saying it again beats saying nothing.
    @Test func aPoolOfOneStillAnswers() {
        let only = [PassportFact(id: "only", text: "One.")]
        #expect(PassportFacts.draw(from: only, avoiding: "only")?.id == "only")
        #expect(PassportFacts.draw(from: [], avoiding: nil) == nil)
    }
}

@Suite struct OriginStampTests {
    /// `hashValue` is salted per launch, so a stamp built on it would change
    /// silhouette every time the app starts. This is the guard against someone
    /// reaching for the obvious thing.
    @Test func acountryKeepsItsSilhouetteBetweenLaunches() {
        #expect(OriginStamp.seed("et") == 217)  // "e" + "t"
        #expect(OriginStamp.Outline.of("et") == OriginStamp.Outline.of("et"))
        #expect(OriginStamp.Outline.of("ET") == OriginStamp.Outline.of("et"))
        #expect(OriginStamp.tilt("et") == OriginStamp.tilt("ET"))
    }

    @Test func theFiveSilhouettesAreAllUsedAcrossTheCatalogue() {
        let used = Set(OriginCode.allCodes.map { OriginStamp.Outline.of($0) })
        #expect(used == Set(OriginStamp.Outline.allCases))
    }

    @Test func everyOutlineDrawsSomething() {
        let box = CGRect(x: 0, y: 0, width: 100, height: 100)
        for outline in OriginStamp.Outline.allCases {
            #expect(!outline.path(in: box).isEmpty)
            #expect(!outline.inner(in: box).isEmpty)
            // The second rule sits inside the first, never on it.
            #expect(outline.inner(in: box).boundingRect.width < outline.path(in: box).boundingRect.width)
        }
    }
}

@Suite struct CoffeeGlobeTests {
    /// Every origin the catalogue knows has somewhere to be pinned, or it
    /// would earn a stamp and then vanish off the globe beside it.
    @Test func everyOriginOnFileHasAPlaceOnTheGlobe() {
        for iso in OriginCode.allCodes {
            #expect(OriginAtlas.place(iso) != nil, "no coordinate for \(iso)")
        }
    }

    /// The belt is the point of the drawing: a pin outside the tropics would
    /// be drawn against a graticule that says nothing about coffee.
    @Test func everyPinFallsInsideOrBesideTheCoffeeBelt() {
        for (iso, place) in OriginAtlas.places {
            #expect(abs(place.latitude) <= 30, "\(iso) sits at \(place.latitude)°")
            #expect(abs(place.longitude) <= 180)
        }
    }

    @Test func theFarSideOfTheGlobeIsNotDrawn() {
        let globe = CoffeeGlobe(pins: [])
        let centre = CGPoint(x: 50, y: 50)
        let facing = globe.project(latitude: 16, longitude: 38, centre: centre, radius: 40, viewerLongitude: 38)
        #expect(facing.isVisible)
        #expect(facing.depth > 0.99)
        // Dead centre of the viewer's hemisphere lands dead centre of the disc.
        #expect(abs(facing.point.x - 50) < 0.001)
        #expect(abs(facing.point.y - 50) < 0.001)

        let behind = globe.project(latitude: -16, longitude: 218, centre: centre, radius: 40, viewerLongitude: 38)
        #expect(!behind.isVisible)
    }

    @Test func aPinNearTheLimbFadesBeforeItLeaves() {
        let globe = CoffeeGlobe(pins: [])
        let centre = CGPoint(x: 50, y: 50)
        let limb = globe.project(latitude: 0, longitude: 38 + 89, centre: centre, radius: 40, viewerLongitude: 38)
        #expect(limb.isVisible)
        #expect(limb.depth < 0.05)
        // Still inside the disc, right up against its edge.
        #expect(limb.point.x - centre.x > 39)
    }

    @Test func theGlobeDriftsWestToEastAndHoldsWhereItIsAsked() {
        let start = Date(timeIntervalSince1970: 1_000)
        let spin = CoffeeGlobe.Spin(
            from: 0, to: 0, start: .distantPast, duration: 0,
            resume: start.addingTimeInterval(1.5)
        )
        #expect(spin.longitude(at: start, drifting: true) == 0)
        #expect(spin.longitude(at: start.addingTimeInterval(1.4), drifting: true) == 0)
        let after = spin.longitude(at: start.addingTimeInterval(3.5), drifting: true)
        #expect(abs(after - CoffeeGlobe.driftRate * 2) < 0.001)
    }

    /// Reduce Motion stops the drift without stranding the globe mid-glide.
    @Test func reducedMotionLeavesTheGlobeWhereItWasAsked() {
        let spin = CoffeeGlobe.Spin(from: 0, to: 120, start: .distantPast, duration: 0, resume: .distantPast)
        #expect(spin.longitude(at: .now, drifting: false) == 120)
        #expect(spin.longitude(at: .now.addingTimeInterval(60), drifting: false) == 120)
    }

    @Test func aGlideArrivesAndThenStops() {
        let start = Date(timeIntervalSince1970: 1_000)
        let spin = CoffeeGlobe.Spin(
            from: 0, to: 90, start: start, duration: 0.55,
            resume: start.addingTimeInterval(2.55)
        )
        #expect(spin.longitude(at: start, drifting: true) == 0)
        let midway = spin.longitude(at: start.addingTimeInterval(0.275), drifting: true)
        #expect(midway > 45 && midway < 90)
        #expect(spin.longitude(at: start.addingTimeInterval(0.55), drifting: true) == 90)
        #expect(spin.longitude(at: start.addingTimeInterval(2.0), drifting: true) == 90)
    }
}

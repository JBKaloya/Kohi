import Foundation

/// What the archive says about the person who built it.
///
/// Four figures for the card, and the distributions the facts are drawn from.
/// Built from the stores on each open, like `CardProfileData`: the archive is
/// a few dozen cards, so there is nothing here worth caching.
nonisolated struct PassportStats: Equatable, Sendable {
    /// Every cup on file: brews logged against a coffee, brews logged loose,
    /// and cups drunk out.
    let cups: Int

    /// Of those, the ones drunk somewhere that has a name.
    let cupsOutOfHome: Int

    /// Countries the shelf can put a stamp on. Counted by ISO code rather than
    /// by typed name, so "Ethiopia" and "ethiopia " are one origin and the
    /// figure can be read against the catalogue.
    let origins: Int

    /// How many the catalogue knows at all.
    let originsOnFile: Int

    let roasters: Int

    /// Countries those roasters sit in. Only the ones linked to a roaster on
    /// file can be placed, so this is a floor, never an overcount.
    let roasterCountries: Int

    let places: Int
    let cities: Int

    /// Bags per ISO code, lowercased, which is what the stamps are sized and
    /// sorted by. `OriginCode` hands back "ET"; the stamps and the globe both
    /// key on the folded form, so the folding happens once, here.
    let bagsByOrigin: [String: Int]

    /// The English country name behind each ISO code, for the stamp's face.
    let originNames: [String: String]

    let cupsByMethod: [BrewMethod: Int]

    /// Brews per weekday, Sunday first, as `Calendar` numbers them.
    let cupsByWeekday: [Int: Int]

    /// The most revisited venue, and how many separate days it was visited.
    let mostRevisited: (name: String, visits: Int)?

    /// The oldest thing on file. Nil on an empty archive.
    let since: Date?

    /// Nothing has been logged yet, so the card has nothing to say and should
    /// not pretend otherwise.
    var isEmpty: Bool { cups == 0 && origins == 0 && places == 0 }

    static func == (lhs: PassportStats, rhs: PassportStats) -> Bool {
        lhs.cups == rhs.cups
            && lhs.cupsOutOfHome == rhs.cupsOutOfHome
            && lhs.origins == rhs.origins
            && lhs.roasters == rhs.roasters
            && lhs.roasterCountries == rhs.roasterCountries
            && lhs.places == rhs.places
            && lhs.cities == rhs.cities
            && lhs.bagsByOrigin == rhs.bagsByOrigin
            && lhs.cupsByMethod == rhs.cupsByMethod
            && lhs.cupsByWeekday == rhs.cupsByWeekday
            && lhs.mostRevisited?.name == rhs.mostRevisited?.name
            && lhs.mostRevisited?.visits == rhs.mostRevisited?.visits
            && lhs.since == rhs.since
    }

    static let empty = PassportStats(
        cups: 0,
        cupsOutOfHome: 0,
        origins: 0,
        originsOnFile: OriginCode.allCodes.count,
        roasters: 0,
        roasterCountries: 0,
        places: 0,
        cities: 0,
        bagsByOrigin: [:],
        originNames: [:],
        cupsByMethod: [:],
        cupsByWeekday: [:],
        mostRevisited: nil,
        since: nil
    )

    static func make(
        cards: [CoffeeCard],
        looseBrews: [Brew] = [],
        tastings: [Tasting] = [],
        roasters: [Roaster] = [],
        calendar: Calendar = .current
    ) -> PassportStats {
        let out = tastings.filter { !$0.isDeleted }

        var bags: [String: Int] = [:]
        var names: [String: String] = [:]
        for card in cards {
            let country = card.country.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let iso = OriginCode.alpha2(for: country)?.lowercased() else { continue }
            bags[iso, default: 0] += 1
            // The first spelling seen wins, so the stamp keeps the catalogue's
            // own wording rather than whatever the last label happened to say.
            if names[iso] == nil { names[iso] = country }
        }

        let brews = cards.flatMap(\.brews) + looseBrews
        var byMethod: [BrewMethod: Int] = [:]
        var byWeekday: [Int: Int] = [:]
        for brew in brews {
            if let method = brew.method { byMethod[method, default: 0] += 1 }
            byWeekday[calendar.component(.weekday, from: brew.date), default: 0] += 1
        }

        let roasterNames = Set(
            cards.map { $0.roaster.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )
        let linked = Set(cards.compactMap(\.roasterId))
        let roasterCountries = Set(
            roasters.filter { linked.contains($0.id) }
                .map { $0.country.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )

        let groups = PlaceKey.group(out)
        let cities = Set(
            groups.compactMap { $0.place.city?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
        )
        let revisited = groups.max { $0.visits < $1.visits }

        let dates = cards.map(\.createdAt) + out.map(\.date) + looseBrews.map(\.date)

        return PassportStats(
            cups: brews.count + out.count,
            cupsOutOfHome: out.filter { $0.place != nil }.count,
            origins: bags.count,
            originsOnFile: OriginCode.allCodes.count,
            roasters: roasterNames.count,
            roasterCountries: roasterCountries.count,
            places: groups.count,
            cities: cities.count,
            bagsByOrigin: bags,
            originNames: names,
            cupsByMethod: byMethod,
            cupsByWeekday: byWeekday,
            mostRevisited: revisited.map { ($0.place.name, $0.visits) },
            since: dates.min()
        )
    }

    /// The origins to stamp, most drunk first. Ties break on the ISO code so
    /// the row does not reshuffle itself between two openings.
    func topOrigins(_ limit: Int) -> [(iso: String, name: String, bags: Int)] {
        bagsByOrigin
            .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
            .prefix(limit)
            .map { (iso: $0.key, name: originNames[$0.key] ?? $0.key.uppercased(), bags: $0.value) }
    }
}

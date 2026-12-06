import Foundation

/// One line the archive can say about itself, drawn fresh on each open.
nonisolated struct PassportFact: Identifiable, Equatable, Sendable {
    /// Stable across launches, so the last one shown can be remembered and
    /// avoided. Never the index: the pool changes size as the archive grows.
    let id: String
    let text: String
}

/// The pool of things worth saying, and the draw.
///
/// A fact whose data is missing is never rendered with a hole in it — it is
/// left out of the pool entirely, so an archive of three cards simply has
/// less to say rather than something wrong to say.
nonisolated enum PassportFacts {
    static func pool(_ stats: PassportStats) -> [PassportFact] {
        var facts: [PassportFact] = []

        // The shelf's centre of gravity. Needs a second origin, or "leads" is
        // a claim about a field of one.
        if stats.origins >= 2, let top = stats.topOrigins(1).first {
            let bags = stats.bagsByOrigin.values.reduce(0, +)
            let share = percent(top.bags, of: bags)
            facts.append(
                PassportFact(
                    id: "shelf-leader",
                    text: "\(top.name) leads your shelf — \(share) % of it, \(bagCount(top.bags))."
                )
            )
        }

        // How the cups are actually made, against how the kit suggests.
        if let (method, count) = stats.cupsByMethod.max(by: { ($0.value, $1.key.label) < ($1.value, $0.key.label) }) {
            let total = stats.cupsByMethod.values.reduce(0, +)
            if total >= 5 {
                facts.append(
                    PassportFact(
                        id: "method-share",
                        text: "The \(method.label) carries \(percent(count, of: total)) % of your cups."
                    )
                )
            }
        }

        if stats.roasters >= 3 {
            let countries = stats.roasterCountries
            let tail = countries >= 2 ? ", across \(countries) countries" : ""
            facts.append(
                PassportFact(id: "roasters", text: "\(stats.roasters) roasters on file\(tail).")
            )
        }

        // The slot. Only worth saying once there is a habit to see.
        let totalDays = stats.cupsByWeekday.values.reduce(0, +)
        if totalDays >= 10,
           let (weekday, count) = stats.cupsByWeekday.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }) {
            facts.append(
                PassportFact(
                    id: "weekday",
                    text: "\(dayName(weekday)) is your slot: \(percent(count, of: totalDays)) % of your brews."
                )
            )
        }

        if stats.places >= 2 {
            var text = "\(stats.places) places visited."
            if let best = stats.mostRevisited, best.visits >= 2 {
                text += " Most revisited: \(best.name), \(best.visits) times."
            }
            facts.append(PassportFact(id: "places", text: text))
        }

        // How much of the belt is left. Silent once there is nothing to chase.
        let left = stats.originsOnFile - stats.origins
        if stats.origins >= 3, left > 0 {
            facts.append(
                PassportFact(
                    id: "belt",
                    text: left == 1
                        ? "One country short of the whole belt."
                        : "\(left) countries of the belt still unopened."
                )
            )
        }

        if stats.cupsOutOfHome >= 3, stats.cups > stats.cupsOutOfHome {
            facts.append(
                PassportFact(
                    id: "out",
                    text: "\(percent(stats.cupsOutOfHome, of: stats.cups)) % of your cups were drunk out."
                )
            )
        }

        return facts
    }

    /// Draws one, never the one shown last. With a pool of one, that one comes
    /// back rather than the card going blank.
    static func draw(
        from pool: [PassportFact],
        avoiding last: String?,
        using generator: inout some RandomNumberGenerator
    ) -> PassportFact? {
        guard !pool.isEmpty else { return nil }
        let fresh = pool.filter { $0.id != last }
        return (fresh.isEmpty ? pool : fresh).randomElement(using: &generator)
    }

    static func draw(from pool: [PassportFact], avoiding last: String?) -> PassportFact? {
        var generator = SystemRandomNumberGenerator()
        return draw(from: pool, avoiding: last, using: &generator)
    }

    private static func percent(_ part: Int, of whole: Int) -> Int {
        guard whole > 0 else { return 0 }
        return Int((Double(part) / Double(whole) * 100).rounded())
    }

    private static func bagCount(_ n: Int) -> String {
        n == 1 ? "1 bag" : "\(n) bags"
    }

    private static func dayName(_ weekday: Int) -> String {
        let days = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
        let index = weekday - 1
        return days.indices.contains(index) ? days[index] : "Sunday"
    }
}

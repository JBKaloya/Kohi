import Foundation

/// What a read puts into a new card, and whether that card can go straight
/// into the archive. The edit sheet and a scan that files itself fill a draft
/// by the same rules, so the two ways in never disagree about a field.
enum ScanDraft {
    /// A label has more lines than this even when it is sparse. Below it, the
    /// photo is a wall, a cup, or a thumb over the lens.
    static let cardLineFloor = 4

    enum Verdict: Equatable {
        /// Named well enough to land without a form. It can still be edited.
        case files
        /// Something is missing or uncertain: the edit sheet opens on it.
        case review
    }

    /// Files itself only when the coffee and the roaster were both read and
    /// nothing is left in a script the on-device translator still has to see.
    /// A duplicate is decided before this, against the archive.
    static func verdict(for parsed: ParsedFields, draft: CoffeeCard) -> Verdict {
        guard !parsed.isEmpty else { return .review }
        guard !draft.name.trimmingCharacters(in: .whitespaces).isEmpty,
              !draft.roaster.trimmingCharacters(in: .whitespaces).isEmpty
        else { return .review }
        guard !FieldTranslator.needsTranslation(draft) else { return .review }
        return .files
    }

    /// Fills empty fields from the read. Anything already there wins, so a
    /// slow read never overwrites what someone is in the middle of writing.
    static func fill(_ draft: inout CoffeeCard, from parsed: ParsedFields) {
        func fill(_ keyPath: WritableKeyPath<CoffeeCard, String>, _ value: String?) {
            guard let value, draft[keyPath: keyPath].isEmpty else { return }
            draft[keyPath: keyPath] = value
        }
        fill(\.name, parsed.name)
        fill(\.roaster, parsed.roaster)
        fill(\.country, parsed.country)
        fill(\.region, parsed.region)
        fill(\.producer, parsed.producer)
        fill(\.altitude, parsed.altitude)
        fill(\.variety, parsed.variety)
        fill(\.process, parsed.process)
        if draft.tastingNotes.isEmpty { draft.tastingNotes = parsed.tastingNotes }
        if draft.labelCode == nil { draft.labelCode = parsed.labelCode }
        if draft.productURL == nil { draft.productURL = parsed.productURL }
        if draft.recipeSuggestion == nil { draft.recipeSuggestion = parsed.recipe }
        if draft.sourceLanguage == nil { draft.sourceLanguage = parsed.sourceLanguage }
        draft.originalFields.merge(parsed.originalFields) { current, _ in current }
        fillBag(&draft, from: parsed)
    }

    private static func fillBag(_ draft: inout CoffeeCard, from parsed: ParsedFields) {
        func fill<Value>(_ keyPath: WritableKeyPath<CoffeeCard, Value?>, _ value: Value?) {
            guard let value, draft[keyPath: keyPath] == nil else { return }
            draft[keyPath: keyPath] = value
        }
        fill(\.roastLevel, parsed.roastLevel)
        fill(\.agtron, parsed.agtron)
        fill(\.roastedOn, parsed.roastedOn)
        fill(\.harvest, parsed.harvest)
        fill(\.cuppingScore, parsed.cuppingScore)
        if let price = parsed.price, NumberRange.price(in: parsed.currency ?? draft.currency).contains(price) {
            fill(\.price, price)
        }
        fill(\.currency, parsed.currency)
        fill(\.bagWeightG, parsed.bagWeightG)
        fill(\.lot, parsed.lot)
        fill(\.decafMethod, parsed.decafMethod)
        fill(\.productURL, parsed.productURL)

        if parsed.isDecaf == true, !draft.isDecaf {
            draft.isDecaf = true
        }
    }
}

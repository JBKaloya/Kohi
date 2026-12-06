import Foundation
import Testing
@testable import Kohi

@MainActor
struct TasteAgainTests {
    private let crible = Place(name: "Crible", address: "75 Rue Buffon", latitude: 48.84, longitude: 2.36)
    private let root = UUID(uuidString: "AAAAAAAA-0000-0000-0000-000000000001")!

    private func cup(
        id: UUID = UUID(),
        name: String = "Sidra",
        cardID: UUID? = nil,
        firstTastingID: UUID? = nil,
        date: Date = Date(timeIntervalSince1970: 1_700_000_000)
    ) -> Tasting {
        Tasting(
            id: id,
            date: date,
            context: .out(place: crible, placeID: "crible"),
            cardID: cardID,
            firstTastingID: firstTastingID,
            coffee: TastedCoffee(name: name, roaster: "Fève", country: "Colombia"),
            method: .filter,
            brewer: .v60,
            methodNote: "slow",
            price: CupPrice(amount: Decimal(string: "5.50")!, currency: "EUR"),
            photos: ["cup.heic"],
            ratingHalves: 8,
            taste: TasteProfile(acidity: 7),
            flavors: [FlavorTag(custom: "Strawberry")],
            note: "at the bar"
        )
    }

    @Test func aLaterCupCopiesTheCoffeeAndStartsTheScoreEmpty() {
        let source = cup(id: root)
        let draft = TastingDraft(tasteAgain: source)
        #expect(draft.id != source.id)
        #expect(draft.place == source.place)
        #expect(draft.placeID == "crible")
        #expect(!draft.placeIsAutomatic)
        #expect(draft.coffee == source.coffee)
        #expect(draft.method == .v60)
        #expect(draft.methodNote == "slow")
        #expect(draft.price == source.price)
        #expect(draft.photos.isEmpty)
        #expect(draft.ratingHalves == nil)
        #expect(draft.taste == TasteProfile())
        #expect(draft.flavors.isEmpty)
        #expect(draft.note.isEmpty)
        #expect(draft.firstTastingID == source.id)

        let saved = draft.tasting(base: nil)
        #expect(saved.id == draft.id)
        #expect(saved.firstTastingID == source.id)
        #expect(saved.seriesID == source.id)
        #expect(saved.ratingHalves == nil)
        #expect(saved.note == nil)
        #expect(saved.photos.isEmpty)
        #expect(saved.coffee.name == "Sidra")
        #expect(saved.place?.name == "Crible")
        #expect(saved.brewer == .v60)
        #expect(saved.methodNote == nil)
    }

    @Test func tastingAgainFromARevisitKeepsTheRoot() {
        let first = cup(id: root)
        let second = cup(firstTastingID: first.id)
        let draft = TastingDraft(tasteAgain: second)
        #expect(draft.firstTastingID == first.id)
        #expect(draft.tasting(base: nil).seriesID == first.id)
        #expect(draft.tasting(base: nil).id != second.id)
    }

    @Test func editingKeepsTheSeriesLink() {
        let tasting = cup(id: root, firstTastingID: UUID())
        let draft = TastingDraft(tasting)
        #expect(draft.firstTastingID == tasting.firstTastingID)
        let saved = draft.tasting(base: tasting)
        #expect(saved.id == tasting.id)
        #expect(saved.firstTastingID == tasting.firstTastingID)
    }

    @Test func anAutomaticSuggestionDoesNotReplaceTheCopiedPlace() {
        var draft = TastingDraft(tasteAgain: cup())
        draft.autofill(Place(name: "Other", address: "", latitude: 1, longitude: 1), "other")
        #expect(draft.place?.name == "Crible")
    }

    @Test func aRevisitSkipsWhatIsInTheCupAndKeepsThePlace() {
        let steps = TastingFlowSteps(placeKnown: false, coffeeKnown: true)
        #expect(steps.steps == [.place, .coffee, .made, .rating, .remember])
        #expect(steps.current == .place)
        #expect(!steps.steps.contains(.source))

        let bothKnown = TastingFlowSteps(placeKnown: true, coffeeKnown: true)
        #expect(bothKnown.steps == [.coffee, .made, .rating, .remember])
        #expect(bothKnown.current == .coffee)
    }

    @Test func theNoteAsksWhatChangedOnceTheCoffeeIsKnown() {
        #expect(
            TastingNotePrompt.text(isRevisit: false)
                == "What do you notice? Anything particular in how the barista made it?"
        )
        #expect(TastingNotePrompt.text(isRevisit: true) == "What's different from last time?")

        let card = UUID()
        let earlier = cup(cardID: card)
        var draft = TastingDraft()
        #expect(!TastingRevisit.applies(to: draft, among: [earlier]))

        draft.firstTastingID = earlier.id
        #expect(TastingRevisit.applies(to: draft, among: []))

        draft.firstTastingID = nil
        draft.cardID = card
        draft.coffee.name = "Something else"
        #expect(TastingRevisit.applies(to: draft, among: [earlier]))

        draft.cardID = nil
        draft.coffee.name = "sidra"
        #expect(TastingRevisit.applies(to: draft, among: [earlier]))

        draft.coffee.name = "A new coffee"
        #expect(!TastingRevisit.applies(to: draft, among: [earlier]))

        draft.id = earlier.id
        draft.coffee.name = "Sidra"
        #expect(!TastingRevisit.applies(to: draft, among: [earlier]))
    }

    @Test func aSeriesListsTheCupsNewestFirstAndLeavesOtherCoffeesOut() {
        let name = UUID().uuidString
        let store = TastingStore(
            files: JSONFileStore(filename: "taste-again-\(name).json"),
            ledgerFile: JSONDocumentStore(filename: "taste-again-ledger-\(name).json")
        )
        let first = store.add(cup(id: root, date: Date(timeIntervalSince1970: 1_700_000_000)))
        let later = store.add(cup(
            firstTastingID: first.id,
            date: Date(timeIntervalSince1970: 1_700_000_500)
        ))
        store.add(cup(name: "Other", date: Date(timeIntervalSince1970: 1_700_000_800)))
        #expect(store.series(of: later).map(\.id) == [later.id, first.id])
        #expect(store.series(of: first).map(\.id) == [later.id, first.id])
    }

    @Test func anOldTastingWithoutASeriesDecodes() throws {
        var object = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(cup(id: root))) as? [String: Any]
        )
        object.removeValue(forKey: "firstTastingID")
        let restored = try JSONDecoder().decode(Tasting.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(restored.firstTastingID == nil)
        #expect(restored.seriesID == root)
    }

    @Test func theSeriesColumnRoundTripsAndAnOldRowDecodes() throws {
        let linked = UUID(uuidString: "BBBBBBBB-0000-0000-0000-000000000002")!
        let tasting = cup(id: root, firstTastingID: linked)
        let row = TastingRow(tasting: tasting, userID: UUID())
        #expect(row.first_tasting_id == linked)
        #expect(row.toTasting().firstTastingID == linked)

        var json = try SyncParityTests.dictionary(from: row)
        #expect(json["first_tasting_id"] != nil)
        json.removeValue(forKey: "first_tasting_id")
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(TastingRow.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.toTasting().firstTastingID == nil)
    }

    @Test func theMigrationAddsTheSeriesColumnWithoutAForeignKey() throws {
        let sql = try String(
            contentsOf: URL(fileURLWithPath: #filePath)
                .deletingLastPathComponent()
                .deletingLastPathComponent()
                .appending(path: "supabase/migrations/0039_tasting_series.sql"),
            encoding: .utf8
        )
        #expect(sql.contains("alter table public.tastings"))
        #expect(sql.contains("add column if not exists first_tasting_id uuid"))
        #expect(!sql.localizedCaseInsensitiveContains("references"))
    }
}

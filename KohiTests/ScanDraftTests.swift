import Foundation
import Testing
@testable import Kohi

/// A scan read well enough lands in the grid on its own; anything less opens
/// the form, as before.
struct ScanDraftTests {
    private func read(name: String? = nil, roaster: String? = nil, lines: Int = 12) -> ParsedFields {
        var parsed = ParsedFields()
        parsed.name = name
        parsed.roaster = roaster
        parsed.country = "Ethiopia"
        parsed.linesRead = lines
        return parsed
    }

    private func verdict(_ parsed: ParsedFields) -> ScanDraft.Verdict {
        var draft = CoffeeCard()
        ScanDraft.fill(&draft, from: parsed)
        return ScanDraft.verdict(for: parsed, draft: draft)
    }

    @Test func aNamedCoffeeFromAKnownRoasterFilesItself() {
        #expect(verdict(read(name: "Chelbesa", roaster: "Fève")) == .files)
    }

    @Test func aMissingNameOrRoasterOpensTheForm() {
        #expect(verdict(read(roaster: "Fève")) == .review)
        #expect(verdict(read(name: "Chelbesa")) == .review)
        #expect(verdict(read(name: "  ", roaster: "Fève")) == .review)
    }

    @Test func anEmptyReadOpensTheForm() {
        #expect(verdict(ParsedFields()) == .review)
    }

    @Test func whatIsAlreadyThereWins() {
        var draft = CoffeeCard(name: "Typed", roaster: "")
        ScanDraft.fill(&draft, from: read(name: "Read", roaster: "Fève"))
        #expect(draft.name == "Typed")
        #expect(draft.roaster == "Fève")
        #expect(draft.country == "Ethiopia")
    }
}

/// The tile at the head of the grid: it lands only as the card it filed, and
/// a scan that has started landing cannot then dissolve.
@MainActor
struct FormingCardTests {
    private func store() -> CardStore {
        CardStore(files: CardFileStore(url: URL(fileURLWithPath: "/tmp/kohi-forming-\(UUID().uuidString).json")))
    }

    @Test func aScanFormsThenLandsAsItsCard() {
        let store = store()
        let id = store.beginForming()
        #expect(store.forming?.stage == .reading)
        let card = UUID()
        store.formingFiled(as: card)
        #expect(store.forming?.stage == .filling)
        store.landForming(UUID())
        #expect(store.forming?.stage == .filling)
        store.landForming(card)
        #expect(store.forming?.stage == .landing)
        store.dissolveForming()
        #expect(store.forming?.stage == .landing)
        #expect(store.forming?.id == id)
    }

    @Test func aLatePreviewDoesNotReachTheNextScan() {
        let store = store()
        let first = store.beginForming()
        store.beginForming()
        store.setFormingImage(nil, for: first)
        store.dissolveForming()
        #expect(store.forming?.stage == .dissolving)
        #expect(store.forming?.id != first)
    }
}

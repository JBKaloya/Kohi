import Foundation
import Testing
@testable import Kohi

/// 23 November, from a tester: notes read off a café's card went missing,
/// "toffee" typed under In your cup came back as Caramelized, "Bergamote"
/// could not be added, and a wrong note could not be taken out.
struct FlavorEntryTests {
    // MARK: - On the pack

    @Test func notesTheWheelFilesTogetherAreAllKept() {
        let merged = PackNotes.merging(["Caramel", "Bergamot"], with: ["Toffee", "Black tea"])
        #expect(merged == ["Caramel", "Bergamot", "Toffee", "Black tea"])
    }

    @Test func oneFlavourInTwoLanguagesIsStillOneNote() {
        #expect(PackNotes.merging(["Peach"], with: ["pêche"]) == ["Peach"])
        #expect(PackNotes.merging(["Chocolat"], with: ["chocolate"]) == ["Chocolat"])
    }

    @Test func everyPrintedNoteIsAChipInItsPrintedWords() {
        let tags = PackNotes.flavors(["Caramel", "Toffee", "Bergamot", "Black tea", "Chocolat", "sun muscat"])
        #expect(tags.map(\.displayName) == ["Caramel", "Toffee", "Bergamot", "Black tea", "Chocolat", "sun muscat"])
        #expect(Set(tags.map(\.id)).count == tags.count)
        #expect(tags.first { $0.displayName == "Chocolat" }?.id == "nutty-cocoa-cocoa-chocolate")
        #expect(tags.first { $0.displayName == "Black tea" }?.isCustom == false)
    }

    @Test func aScanKeepsMoreThanSixNotes() {
        var parsed = ParsedFields()
        parsed.tastingNotes = ["Bergamot", "Toffee", "Caramel", "Plum", "Fig", "Honey", "Lime", "Rose"]
        var draft = TastingDraft()
        draft.fill(from: parsed)
        #expect(draft.coffee.packFlavors.count == 8)
    }

    // MARK: - In your cup

    @Test func aTypedNoteIsKeptAsTyped() {
        let selection = FlavorEntry.adding("toffee", to: [])
        #expect(selection.map(\.displayName) == ["toffee"])
        #expect(selection.first?.isCustom == true)
    }

    @Test func bergamoteGoesInBesideBlackTea() {
        let selection = FlavorEntry.adding("Bergamote", to: [FlavorTag(id: "floral-black-tea")])
        #expect(selection.map(\.displayName) == ["Black Tea", "Bergamote"])
    }

    @Test func aCommaAddsTwoAndThereIsNoLimit() {
        var selection = FlavorEntry.adding("bergamote, toffee", to: [])
        #expect(selection.count == 2)
        for index in 0..<30 { selection = FlavorEntry.adding("note \(index)", to: selection) }
        #expect(selection.count == 32)
    }

    @Test func theSameWordsTwiceAreOneNote() {
        let once = FlavorEntry.adding("Toffee", to: [])
        #expect(FlavorEntry.adding("toffee", to: once) == once)
        #expect(FlavorEntry.adding("  ", to: once) == once)
    }

    @Test func anyNoteCanBeTakenOut() {
        var selection = [FlavorTag(id: "floral-black-tea"), FlavorTag(custom: "Bergamote")]
        selection.removeFlavor("floral-black-tea")
        #expect(selection.map(\.displayName) == ["Bergamote"])
        selection.removeFlavor(FlavorTag(custom: "Bergamote").id)
        #expect(selection.isEmpty)
    }

    @Test func everyRowCarriesARemoveButton() throws {
        let source = try String(
            contentsOf: DevBrief10.kohiRoot.appending(path: "Design/TastingBlocks.swift"),
            encoding: .utf8
        )
        #expect(source.contains("selection.removeFlavor(tag.id)"))
        #expect(source.contains("accessibilityAction(named: Copy.removeNamed"))
    }

    // MARK: - Ask

    @Test func returnSendsTheQuestion() {
        #expect(AskEntry.submitted("Why is it sour?") == nil)
        #expect(AskEntry.submitted("Why is it sour?\n") == "Why is it sour?")
        #expect(AskEntry.submitted("Why is\nit sour?") == "Why is it sour?")
    }
}

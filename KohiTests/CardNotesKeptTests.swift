import Foundation
import Testing
@testable import Kohi

/// The notes read off a café's card are still offered under In your cup,
/// whatever was tapped on the way there, and come back when the tasting is
/// opened again. Reported on build 18: scanned "orange, sucre de canne,
/// chocolat", then had to type them again at the cup.
struct CardNotesKeptTests {
    private func scanned(_ notes: [String]) -> TastingDraft {
        var parsed = ParsedFields()
        parsed.name = "Kenya Tekangu"
        parsed.roaster = "Belleville"
        parsed.country = "Kenya"
        parsed.tastingNotes = notes
        var draft = TastingDraft()
        draft.fill(from: parsed)
        return draft
    }

    @Test func theCardsNotesAreOfferedInTheCup() {
        let draft = scanned(["Orange", "Sucre de canne", "Chocolat"])
        #expect(draft.coffee.packFlavors.count == 3)
    }

    /// The link offer comes back when the vision read lands, which can be on
    /// How was it?. A card on the shelf without notes took them all away.
    @Test func linkingACardWithoutNotesKeepsTheScannedOnes() {
        var draft = scanned(["Orange", "Sucre de canne", "Chocolat"])
        let shelf = CoffeeCard(name: "Kenya Tekangu", roaster: "Belleville", country: "Kenya")
        draft.link(shelf)
        #expect(draft.cardID == shelf.id)
        #expect(draft.coffee.tastingNotes == ["Orange", "Sucre de canne", "Chocolat"])
        #expect(draft.coffee.packFlavors.count == 3)
    }

    @Test func linkingACardWithOtherNotesAddsThemAfter() {
        var draft = scanned(["Orange", "Chocolat"])
        var shelf = CoffeeCard(name: "Kenya Tekangu", roaster: "Belleville", country: "Kenya")
        shelf.tastingNotes = ["chocolate", "Blackcurrant"]
        draft.link(shelf)
        #expect(draft.coffee.tastingNotes == ["Orange", "Chocolat", "Blackcurrant"])
    }

    @Test func linkingKeepsWhatTheCardLeavesEmpty() {
        var parsed = ParsedFields()
        parsed.name = "Kenya Tekangu"
        parsed.region = "Nyeri"
        parsed.process = "Washed"
        var draft = TastingDraft()
        draft.fill(from: parsed)
        let shelf = CoffeeCard(name: "Kenya Tekangu", roaster: "Belleville", country: "Kenya")
        draft.link(shelf)
        #expect(draft.coffee.roaster == "Belleville")
        #expect(draft.coffee.country == "Kenya")
        #expect(draft.coffee.region == "Nyeri")
        #expect(draft.coffee.process == "Washed")
    }

    @Test func aCoffeeTastedBeforeKeepsTheScannedNotes() {
        var draft = scanned(["Orange", "Sucre de canne"])
        draft.adopt(TastedCoffee(name: "Kenya Tekangu", roaster: "Belleville"))
        #expect(draft.coffee.tastingNotes == ["Orange", "Sucre de canne"])
    }

    /// Steps 4 and 5 of the report: pick some, add one by hand, save, reopen.
    @Test func pickedAndTypedFlavorsSurviveSavingAndReopening() {
        var draft = scanned(["Orange", "Sucre de canne", "Chocolat"])
        let offered = draft.coffee.packFlavors
        draft.flavors = [offered[0].unrated, offered[2].unrated, FlavorTag(custom: "Bergamote")]

        let saved = draft.tasting(base: nil)
        let reopened = TastingDraft(saved)
        #expect(reopened.coffee.tastingNotes == ["Orange", "Sucre de canne", "Chocolat"])
        #expect(reopened.flavors.map(\.id) == draft.flavors.map(\.id))
        #expect(reopened.coffee.packFlavors.map(\.id) == offered.map(\.id))
    }

    @Test func nothingPickedLosesNothing() {
        let draft = scanned(["Orange", "Chocolat"])
        let reopened = TastingDraft(draft.tasting(base: nil))
        #expect(reopened.flavors.isEmpty)
        #expect(reopened.coffee.tastingNotes == ["Orange", "Chocolat"])
    }

    @Test func aCardWithoutNotesStillTakesOnesTypedByHand() {
        var draft = scanned([])
        #expect(draft.coffee.packFlavors.isEmpty)
        draft.flavors = [FlavorTag(custom: "Bergamote")]
        let reopened = TastingDraft(draft.tasting(base: nil))
        #expect(reopened.flavors.map(\.displayName) == ["Bergamote"])
    }
}

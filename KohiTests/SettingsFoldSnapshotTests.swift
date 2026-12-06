import SwiftUI
import Testing

@testable import Kohi

/// Brief #11 §4–6 — twelve sections folded into five, and the rows that became
/// controls.
///
/// The folds open on a tap, which a static frame cannot make, so the fold is
/// snapshotted on its own with `open` already set rather than by driving
/// `ProfileSheet`. The sheet itself is caught shut, which is the state it opens
/// in and the one the restructuring was for.
@MainActor
@Suite struct SettingsFoldSnapshotTests {
    private static func world() -> AppEnvironment {
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName: "kohi-fold-\(name)")!
        let setup = SetupStore(files: JSONDocumentStore(filename: "setup-fold-\(name).json"))
        setup.setName("Jean-Baptiste")
        for item in [
            Equipment(kind: .brewer, brand: "Hario", model: "V60 02", brewerType: BrewerType.v60.storageValue),
            Equipment(kind: .grinder, brand: "Comandante", model: "C40 MK4", adjustment: .clicks),
            Equipment(kind: .kettle, brand: "Fellow", model: "Stagg EKG"),
        ] {
            setup.add(item)
            if item.kind != .kettle { setup.setDefault(item, for: .v60, on: true) }
        }
        return AppEnvironment(
            store: CardStore(files: CardFileStore(url: URL(fileURLWithPath: "/tmp/kohi-fold-cards-\(name).json"))),
            roasters: RoasterStore(
                files: JSONFileStore(filename: "roasters-fold-\(name).json"),
                seedStamp: JSONDocumentStore(filename: "roaster-stamp-fold-\(name).json")
            ),
            places: PlaceIndex(places: [], notes: JSONDocumentStore(filename: "place-notes-fold-\(name).json")),
            setup: setup,
            recipes: RecipeStore(files: JSONFileStore(filename: "recipes-fold-\(name).json")),
            tastings: TastingStore(
                files: JSONFileStore(filename: "tastings-fold-\(name).json"),
                ledgerFile: JSONDocumentStore(filename: "tastings-ledger-fold-\(name).json")
            ),
            looseBrews: LooseBrewStore(
                files: JSONFileStore(filename: "loose-brews-fold-\(name).json"),
                ledgerFile: JSONDocumentStore(filename: "loose-brews-ledger-fold-\(name).json")
            ),
            account: AccountStore(),
            setupFlow: SetupFlowController(),
            sync: SyncCoordinator(outbox: SyncOutbox()),
            flags: AIFlags(defaults: defaults),
            lotFlags: LotFlags(defaults: defaults),
            aiEvents: AIEventLog(),
            feedback: AIFeedbackStore(files: JSONFileStore(filename: "feedback-fold-\(name).json")),
            cardLooks: CardLookStore(defaults: defaults),
            surfaces: SurfaceStore(defaults: defaults),
            stamps: StampLibrary(),
            stampRefresh: StampRefresh()
        )
    }

    /// Five labels and five tags, so the whole of settings is one screenful
    /// again. The passport is above, and the archive here is empty, so it is
    /// correctly absent.
    @Test func theSheetOpensShut() {
        SnapshotSupport.image(of: Self.world().apply(ProfileSheet()), height: 700)
    }

    /// The kit as a rail: one piece to a page, no autoplay, and a segmented
    /// bar that says where you are without timing anything.
    @Test func theKitFoldOpensOnTheRail() {
        SnapshotSupport.image(of: OpenFold(title: "My kit", tag: "3 pieces · 1 default") {
            KitRail(
                items: Self.world().setup.equipment,
                onEdit: { _ in },
                onAdd: { _ in }
            )
        }, height: 230)
    }

    /// The last page of the rail: six *Add a …* rows became one.
    @Test func theRailEndsOnTheAddPage() {
        SnapshotSupport.image(of: OpenFold(title: "My kit", tag: "no pieces yet") {
            KitRail(items: [], onEdit: { _ in }, onAdd: { _ in })
        }, height: 230)
    }

    /// A fold whose body is a well cut into the page, not a card laid on it.
    @Test func aFoldOpensOntoAWell() {
        SnapshotSupport.image(of: OpenFold(title: "Intelligence", tag: "2 on") {
            VStack(alignment: .leading, spacing: 18) {
                SwitchSpecimen(title: "Flavour origin", fallback: "Notes keep the words printed on the bag.", isOn: true)
                SwitchSpecimen(title: "Suggested corrections", fallback: "A scan files exactly what it read.", isOn: false)
                SwitchSpecimen(title: "Dictation", fallback: "Paused for everyone right now.", isOn: false, isDisabled: true)
            }
        }, height: 300)
    }

    /// The fold, held open, with the chrome a settings sheet puts round it.
    private struct OpenFold<Content: View>: View {
        let title: String
        var tag: String
        @ViewBuilder var content: () -> Content
        @State private var open: Int? = 0

        var body: some View {
            SettingsFold(title: title, tag: tag, open: $open, id: 0, content: content)
                .padding(.horizontal, 26)
                .padding(.vertical, 16)
        }
    }

    /// `ProfileSheet.switchRow` is private, so the specimen restates its
    /// shape: the fallback sentence stays, and a paused row keeps its switch
    /// visible and dead.
    private struct SwitchSpecimen: View {
        let title: String
        let fallback: String
        var isOn: Bool
        var isDisabled = false

        var body: some View {
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(Typography.value).foregroundStyle(Palette.ink)
                    Text(fallback).font(Typography.tag).foregroundStyle(Palette.inkMuted)
                }
                Spacer(minLength: 8)
                LiquidToggle(isOn: .constant(isOn), label: title, height: 30)
                    .disabled(isDisabled)
                    .opacity(isDisabled ? 0.45 : 1)
            }
        }
    }
}

private extension AppEnvironment {
    func apply<V: View>(_ view: V) -> some View {
        view.appEnvironment(self)
    }
}

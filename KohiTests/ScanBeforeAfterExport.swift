import SwiftUI
import Testing
import UIKit
@testable import Kohi

/// Before and after on the testers' real bags: the device's own read of each
/// photo, the vision read recorded by scripts/scan-bench.ts, then what the
/// tasting offers under How was it?. Writes PNGs and a report into
/// .private/before-after/<avant|apres>/. Runs only when
/// .private/before-after/.run exists.
@Suite(.serialized)
@MainActor
struct ScanBeforeAfterExport {
    private static let repo = URL(fileURLWithPath: "/Users/jbkaloya/Documents/Kohi")
    private static let fixtures = repo.appending(path: ".private/scan-fixtures")
    private static let bench = repo.appending(path: ".private/scan-bench-2026-11-22-09-43.md")
    private static let label = "\(#filePath)".contains("/kohi-before/") ? "avant" : "apres"

    @Test func export() async throws {
        let root = Self.repo.appending(path: ".private/before-after")
        guard FileManager.default.fileExists(atPath: root.appending(path: ".run").path) else { return }
        let folder = root.appending(path: Self.label)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

        let vision = Self.visionNotes()
        var rows: [[String: Any]] = []
        let world = Self.world()

        let cases = try FileManager.default.contentsOfDirectory(at: Self.fixtures, includingPropertiesForKeys: nil)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
        for folderURL in cases {
            let slug = folderURL.lastPathComponent
            guard let data = try? Data(contentsOf: folderURL.appending(path: "truth.json")),
                  let truth = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let printed = truth["notes"] as? [String], !printed.isEmpty else { continue }
            let photos = ((try? FileManager.default.contentsOfDirectory(at: folderURL, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.lastPathComponent.range(of: #"^\d+\.(jpe?g|png|heic)$"#, options: [.regularExpression, .caseInsensitive]) != nil }
                .sorted { (Int($0.deletingPathExtension().lastPathComponent) ?? 0) < (Int($1.deletingPathExtension().lastPathComponent) ?? 0) }
            guard let first = photos.first else { continue }

            let lines = await TextExtractor.readFromURL(first)
            var parsed = FieldParser.parse(lines)
            parsed.linesRead = lines.count
            let local = parsed.tastingNotes
            let read = vision[slug] ?? []
            let asksVision = parsed.wantsVisionAssist || parsed.isEmpty
            if asksVision, !read.isEmpty {
                var model = ParsedFields()
                model.tastingNotes = read
                parsed.fillMissing(from: model)
            }

            var draft = TastingDraft()
            draft.coffee.name = (truth["name"] as? String) ?? slug
            draft.coffee.roaster = (truth["roaster"] as? String) ?? ""
            draft.fill(from: parsed)
            let chips = draft.coffee.packFlavors.map(\.displayName)
            let lost = printed.filter { note in
                let p = ScanBenchmarkTests.folded(note)
                return !chips.contains { ScanBenchmarkTests.folded($0) == p }
            }
            rows.append([
                "slug": slug, "printed": printed, "local": local, "vision": read,
                "asksVision": asksVision, "kept": draft.coffee.tastingNotes,
                "chips": chips, "lost": lost,
            ])

            let image = try await Self.capture(
                world.apply(TastingFlow(requestsLocation: false, startsAt: .rating, draft: draft)),
                height: 1_150
            )
            try Self.write(image, to: folder.appending(path: "\(slug).png"))
        }

        // In your cup on Chelchele: tick Black tea from the pack, then type
        // Bergamote and toffee.
        var typed = TastingDraft()
        typed.coffee.name = "Chelchele"
        typed.coffee.roaster = "Townsfolk"
        typed.coffee.tastingNotes = ["Bergamot", "Black tea", "Smooth", "Lemon Candy"]
        if let blackTea = typed.coffee.packFlavors.first(where: { $0.displayName.lowercased().contains("black tea") }) {
            typed.flavors = [blackTea.unrated]
        }
        typed.flavors = BeforeAfterTyping.add("Bergamote", to: typed.flavors)
        typed.flavors = BeforeAfterTyping.add("toffee", to: typed.flavors)
        rows.append(["slug": "typed", "selection": typed.flavors.map(\.displayName)])
        try Self.write(
            try await Self.capture(
                world.apply(TastingFlow(requestsLocation: false, startsAt: .rating, draft: typed)),
                height: 1_150
            ),
            to: folder.appending(path: "zz-in-your-cup-typed.png")
        )

        try Self.write(
            try await Self.capture(
                world.apply(AskSheet(context: "Compare: 3 brews of Gakuyuini")),
                height: 852
            ),
            to: folder.appending(path: "zz-ask.png")
        )

        let json = try JSONSerialization.data(withJSONObject: rows, options: [.prettyPrinted, .sortedKeys])
        try json.write(to: folder.appending(path: "report.json"))
    }

    /// The "openai · card" column: what the app's first vision call read.
    private static func visionNotes() -> [String: [String]] {
        guard let text = try? String(contentsOf: bench, encoding: .utf8) else { return [:] }
        var result: [String: [String]] = [:]
        var slug: String?
        var column: Int?
        for line in text.split(separator: "\n").map(String.init) {
            if line.hasPrefix("## ") {
                slug = String(line.dropFirst(3).split(separator: " ").first ?? "")
                column = nil
            } else if line.hasPrefix("| field |") {
                let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
                column = cells.firstIndex(of: "openai · card")
            } else if line.hasPrefix("| notes |"), let slug, let column {
                let cells = line.split(separator: "|", omittingEmptySubsequences: false)
                    .map { $0.trimmingCharacters(in: .whitespaces) }
                    .dropFirst().dropLast()
                let values = Array(cells)
                guard values.indices.contains(column) else { continue }
                let cell = values[column]
                guard cell != "–", !cell.contains("failed") else { continue }
                result[slug] = cell.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            }
        }
        return result
    }

    private static func world() -> AppEnvironment {
        let name = UUID().uuidString
        let defaults = UserDefaults(suiteName: "kohi-before-after-\(name)")!
        return AppEnvironment(
            store: CardStore(files: CardFileStore(url: URL(fileURLWithPath: "/tmp/kohi-ba-cards-\(name).json"))),
            roasters: RoasterStore(
                files: JSONFileStore(filename: "roasters-ba-\(name).json"),
                seedStamp: JSONDocumentStore(filename: "roaster-stamp-ba-\(name).json")
            ),
            places: PlaceIndex(places: [], notes: JSONDocumentStore(filename: "place-notes-ba-\(name).json")),
            setup: SetupStore(files: JSONDocumentStore(filename: "setup-ba-\(name).json")),
            recipes: RecipeStore(files: JSONFileStore(filename: "recipes-ba-\(name).json")),
            tastings: TastingStore(
                files: JSONFileStore(filename: "tastings-ba-\(name).json"),
                ledgerFile: JSONDocumentStore(filename: "tastings-ledger-ba-\(name).json")
            ),
            looseBrews: LooseBrewStore(
                files: JSONFileStore(filename: "loose-brews-ba-\(name).json"),
                ledgerFile: JSONDocumentStore(filename: "loose-brews-ledger-ba-\(name).json")
            ),
            account: AccountStore(),
            setupFlow: SetupFlowController(),
            sync: SyncCoordinator(outbox: SyncOutbox()),
            flags: AIFlags(defaults: defaults),
            lotFlags: LotFlags(defaults: defaults),
            aiEvents: AIEventLog(),
            feedback: AIFeedbackStore(files: JSONFileStore(filename: "feedback-ba-\(name).json")),
            cardLooks: CardLookStore(defaults: defaults),
            surfaces: SurfaceStore(defaults: defaults),
            stamps: StampLibrary(),
            stampRefresh: StampRefresh()
        )
    }

    private final class FrameWindow: UIWindow {
        override var safeAreaInsets: UIEdgeInsets { .zero }
    }

    private static func capture<V: View>(_ view: V, width: CGFloat = 393, height: CGFloat) async throws -> UIImage {
        let root = view
            .frame(width: width, height: height, alignment: .top)
            .background(Palette.paper)
            .environment(\.kohiHapticsEnabled, false)
        let controller = UIHostingController(rootView: root)
        let frame = CGRect(x: 0, y: 0, width: width, height: height)
        let window = FrameWindow(frame: frame)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = controller
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        window.windowScene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
        window.makeKeyAndVisible()
        window.frame = frame
        controller.view.frame = frame
        controller.view.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(900))
        controller.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = 2
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: frame.size, format: format).image { _ in
            window.drawHierarchy(in: frame, afterScreenUpdates: true)
        }
        window.isHidden = true
        window.windowScene = nil
        window.rootViewController = nil
        return image
    }

    private static func write(_ image: UIImage, to url: URL) throws {
        guard let data = image.pngData() else { throw CocoaError(.fileWriteUnknown) }
        try data.write(to: url, options: .atomic)
    }
}

private extension AppEnvironment {
    func apply<V: View>(_ view: V) -> some View {
        view.appEnvironment(self)
    }
}

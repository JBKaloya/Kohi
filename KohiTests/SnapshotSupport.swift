import SnapshotTesting
import SwiftUI
import UIKit
@testable import Kohi

/// Image snapshots are pinned to an iPhone 15 Pro, light, @3x — the size the
/// brief names as the density target. Recording happens on first run (`missing`);
/// after that the committed files under `__Snapshots__/` are the contract.
///
/// `precision` is 0.999, not 1. At 1 a single pixel of antialiasing redrawn by
/// a newer simulator fails a reference that is indistinguishable by eye — the
/// radars did exactly that, three images differing by 34 bytes of PNG. One
/// pixel in a thousand is enough slack for that noise and still small enough
/// that any element appearing, moving or changing colour is caught.
enum SnapshotSupport {
    static let traits = UITraitCollection { traits in
        traits.userInterfaceStyle = .light
        traits.displayScale = 3
        traits.horizontalSizeClass = .compact
        traits.verticalSizeClass = .regular
    }

    static func image<V: View>(
        of view: V,
        width: CGFloat = 393,
        height: CGFloat,
        named name: String? = nil,
        file: StaticString = #filePath,
        testName: String = #function,
        line: UInt = #line
    ) {
        assertSnapshot(
            of: view
                .background(Palette.paper)
                .environment(\.kohiHapticsEnabled, false),
            as: .image(
                precision: 0.999,
                perceptualPrecision: 0.98,
                layout: .fixed(width: width, height: height),
                traits: traits
            ),
            named: name,
            record: .missing,
            file: file,
            testName: testName,
            line: line
        )
    }
}

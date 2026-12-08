import os

/// How long the brew journey takes to answer a tap, readable in Instruments:
/// from the tap that leaves the recipe list to How much? on screen.
@MainActor
enum BrewTiming {
    private static let signposter = OSSignposter(logger: Log.app)
    private static var opening: OSSignpostIntervalState?

    static func picked() {
        signposter.emitEvent("recipe picked")
    }

    static func willOpenHowMuch() {
        close()
        opening = signposter.beginInterval("open how much")
    }

    static func didOpenHowMuch() {
        close()
    }

    private static func close() {
        guard let opening else { return }
        signposter.endInterval("open how much", opening)
        self.opening = nil
    }
}

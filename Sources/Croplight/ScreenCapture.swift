import AppKit
import ScreenCaptureKit

enum ScreenCapture {
    /// Takes a picture of every display at the same moment, each at its native resolution, without the pointer.
    ///
    /// Throws `SCStreamError.userDeclined` when macOS does not let the app record the screen.
    static func freezeDisplays() async throws -> [(screen: NSScreen, image: CGImage)] {
        let configuration = SCScreenshotConfiguration()
        configuration.showsCursor = false
        configuration.dynamicRange = .sdr

        let captures = NSScreen.screens.compactMap { screen in
            screen.cgDirectDisplayID.map { id in
                let capture = Task {
                    try await SCScreenshotManager.captureScreenshot(
                        rect: CGDisplayBounds(id), configuration: configuration
                    ).sdrImage
                }
                return (screen, capture)
            }
        }
        var displays: [(screen: NSScreen, image: CGImage)] = []
        for (screen, capture) in captures {
            guard let image = try await capture.value else { throw SCStreamError(.internalError) }
            displays.append((screen, image))
        }
        return displays
    }
}

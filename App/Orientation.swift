import SwiftUI
import UIKit

/// Turning sideways: only on a big screen (iPhone Duo unfolded, 600+ points on its short side).
/// Phone-size screens, including the Duo's outer screen, stay in portrait.
enum Orientation {
    static let wideMinSide: CGFloat = 600

    static func allowed(for size: CGSize) -> UIInterfaceOrientationMask {
        min(size.width, size.height) >= wideMinSide ? .allButUpsideDown : .portrait
    }

    /// After a fold or unfold: tells iOS the allowed orientations changed, and goes back to
    /// portrait when the app lands on a phone-size screen while sideways.
    @MainActor static func refresh() {
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            guard let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first else { continue }
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
            let mask = allowed(for: window.bounds.size)
            if mask == .portrait, scene.effectiveGeometry.interfaceOrientation.isLandscape {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: .portrait)) { _ in }
            }
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        guard let window else { return .portrait }
        return Orientation.allowed(for: window.bounds.size)
    }
}

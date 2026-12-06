import SwiftUI

#if os(iOS)
import UIKit

@MainActor
final class ExternalDisplayAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: connectingSceneSession.role == .windowExternalDisplay ? "External List Display" : nil,
            sessionRole: connectingSceneSession.role
        )
        if connectingSceneSession.role == .windowExternalDisplay {
            configuration.delegateClass = ExternalDisplaySceneDelegate.self
        }
        return configuration
    }
}

@MainActor
final class ExternalDisplaySceneDelegate: NSObject, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(
        _ scene: UIScene,
        willConnectTo session: UISceneSession,
        options connectionOptions: UIScene.ConnectionOptions
    ) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let window = UIWindow(windowScene: windowScene)
        ExternalDisplayState.shared.connect()
        window.rootViewController = UIHostingController(rootView: ListDisplayView(externalDisplayOnly: true))
        window.makeKeyAndVisible()
        self.window = window
    }
}
#endif

enum ListDisplayWindow {
    static let id = "list-display"
}

@MainActor
@Observable
final class ExternalDisplayState {
    static let shared = ExternalDisplayState()

    private(set) var isConnected = false
    private(set) var isActive = false

    private init() {}

    func connect() {
        isConnected = true
    }

    func disconnect() {
        isConnected = false
    }

    func activate() {
        guard isConnected else { return }
        isActive = true
    }
}

#if os(iOS)
extension ExternalDisplaySceneDelegate {
    func sceneDidDisconnect(_ scene: UIScene) {
        window = nil
        ExternalDisplayState.shared.disconnect()
    }
}
#endif

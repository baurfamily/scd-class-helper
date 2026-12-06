import SwiftUI

#if os(iOS)
import UIKit

@MainActor
final class ExternalDisplayAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        ExternalDisplayState.shared.startMonitoring()
        return true
    }

    func application(
        _ application: UIApplication,
        configurationForConnecting connectingSceneSession: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(
            name: connectingSceneSession.role == .windowExternalDisplayNonInteractive ? "External List Display" : nil,
            sessionRole: connectingSceneSession.role
        )
        if connectingSceneSession.role == .windowExternalDisplayNonInteractive {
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
    #if os(iOS)
    private var observers: [NSObjectProtocol] = []
    private var fallbackWindow: UIWindow?
    #endif

    private init() {
        refreshConnectionState()
    }

    func connect() {
        refreshConnectionState()
    }

    func disconnect() {
        refreshConnectionState()
    }

    func activate() {
        guard isConnected else { return }
        isActive = true
        installFallbackWindowIfNeeded()
    }

    func startMonitoring() {
        #if os(iOS)
        guard observers.isEmpty else { return }
        let names = [
            UIScreen.didConnectNotification,
            UIScreen.didDisconnectNotification,
            UIScene.didActivateNotification,
            UIScene.willDeactivateNotification
        ]
        observers = names.map { name in
            NotificationCenter.default.addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] _ in
                Task { @MainActor in self?.refreshConnectionState() }
            }
        }
        refreshConnectionState()
        #endif
    }

    private func refreshConnectionState() {
        #if os(iOS)
        let hasExternalScene = UIApplication.shared.connectedScenes.contains {
            $0 is UIWindowScene && $0.session.role == .windowExternalDisplayNonInteractive
        }
        let hasExternalScreen = UIScreen.screens.count > 1
        isConnected = hasExternalScene || hasExternalScreen
        if !isConnected {
            isActive = false
            fallbackWindow = nil
        } else if isActive {
            installFallbackWindowIfNeeded()
        }
        #endif
    }

    private func installFallbackWindowIfNeeded() {
        #if os(iOS)
        guard fallbackWindow == nil,
              UIApplication.shared.connectedScenes.contains(where: {
                  $0 is UIWindowScene && $0.session.role == .windowExternalDisplayNonInteractive
              }) == false,
              let screen = UIScreen.screens.dropFirst().first else { return }
        let window = UIWindow(frame: screen.bounds)
        window.screen = screen
        window.rootViewController = UIHostingController(rootView: ListDisplayView(externalDisplayOnly: true))
        window.isHidden = false
        fallbackWindow = window
        #endif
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

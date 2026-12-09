import SwiftUI
#if os(iOS)
import UIKit

@MainActor
@Observable
final class ExternalDisplayManager {
    static let shared = ExternalDisplayManager()

    private(set) var isAvailable = false
    @ObservationIgnored private weak var scene: UIWindowScene?
    @ObservationIgnored private weak var registration: UISceneAccessoryRegistration?

    private init() {}

    func sceneDidConnect(_ scene: UIWindowScene) {
        self.scene = scene
        isAvailable = true
    }

    func sceneDidDisconnect(_ scene: UIWindowScene) {
        guard self.scene === scene else { return }
        self.scene = nil
        let session = ListPresentationSession.shared
        if session.destination == .externalDisplay { session.stop() }
        refreshAvailability()
    }

    func register(_ registration: UISceneAccessoryRegistration) {
        self.registration = registration
        registration.isEnabled = ListPresentationSession.shared.destination == .externalDisplay
        refreshAvailability()
    }

    func setPresenting(_ isPresenting: Bool) {
        registration?.isEnabled = isPresenting
    }

    func refreshAvailability() {
        scene = scene ?? UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.session.role == .windowExternalDisplayNonInteractive }
        isAvailable = registration?.isAvailable == true || scene != nil
        if !isAvailable, ListPresentationSession.shared.destination == .externalDisplay {
            ListPresentationSession.shared.stop()
        }
    }
}

struct ExternalDisplayAccessoryRegistrationView: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> ExternalDisplayAccessoryViewController {
        ExternalDisplayAccessoryViewController()
    }

    func updateUIViewController(
        _ uiViewController: ExternalDisplayAccessoryViewController,
        context: Context
    ) {
        uiViewController.refreshRegistration()
    }
}

@MainActor
final class ExternalDisplayAccessoryViewController: UIViewController {
    private var registration: UISceneAccessoryRegistration?

    override func viewDidLoad() {
        super.viewDidLoad()
        guard UIDevice.current.userInterfaceIdiom == .pad else { return }
        let configuration = UISceneConfiguration(
            name: "External Display",
            sessionRole: .windowExternalDisplayNonInteractive
        )
        configuration.delegateClass = ExternalDisplaySceneDelegate.self
        let accessory = UISceneAccessory.externalNonInteractive(sceneConfiguration: configuration)
        registration = registerSceneAccessory(accessory)
        refreshRegistration()
    }

    override func updateProperties() {
        super.updateProperties()
        refreshRegistration()
    }

    func refreshRegistration() {
        guard let registration else { return }
        ExternalDisplayManager.shared.register(registration)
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
        guard let windowScene = scene as? UIWindowScene,
              session.role == .windowExternalDisplayNonInteractive else { return }
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: ExternalListPresentationView())
        window.makeKeyAndVisible()
        self.window = window
        ExternalDisplayManager.shared.sceneDidConnect(windowScene)
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        guard let windowScene = scene as? UIWindowScene else { return }
        ExternalDisplayManager.shared.sceneDidDisconnect(windowScene)
        window = nil
    }
}

private struct ExternalListPresentationView: View {
    @State private var session = ListPresentationSession.shared
    @State private var displayState = ListDisplayState.shared

    var body: some View {
        Group {
            if session.destination == .externalDisplay, displayState.snapshot != nil {
                ListPresentationContentView()
            } else {
                Color.black
            }
        }
        .ignoresSafeArea()
    }
}
#else
@MainActor
@Observable
final class ExternalDisplayManager {
    static let shared = ExternalDisplayManager()
    private(set) var isAvailable = false
    private init() {}
    func setPresenting(_ isPresenting: Bool) {}
}
#endif

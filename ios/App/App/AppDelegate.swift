import UIKit

// VoicePerfect build 43 — a small native app. No WebView, no
// Capacitor, no plugins. See DictationController.swift for the one
// owner of the microphone and ContentView.swift for the whole UI.

@main
class AppDelegate: UIResponder, UIApplicationDelegate {

    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        VPLog.shared.log("launch, build \(build), iOS \(UIDevice.current.systemVersion)")
        return true
    }

    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "Default Configuration", sessionRole: connectingSceneSession.role)
        config.delegateClass = SceneDelegate.self
        return config
    }
}

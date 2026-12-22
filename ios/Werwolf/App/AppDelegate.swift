import UIKit
import WerwolfKit

final class AppDelegate: NSObject, UIApplicationDelegate {
    static let launchedAt = Date.now

    private static let storage = Storage(directory: AppFolder.url)
    static let model = AppModel(storage: storage)

    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        _ = Self.launchedAt
        #if DEBUG
            if ProcessInfo.processInfo.environment["WERWOLF_RESUME"] == "1" { Self.model.resume() }
            // XCUITest kann nicht mit zwei Fingern dreimal tippen und ruft das Kamera-Blatt so auf
            CFNotificationCenterAddObserver(
                CFNotificationCenterGetDarwinNotifyCenter(), nil,
                { _, _, _, _, _ in
                    Task { @MainActor in
                        let camera = CameraModel.shared
                        let before = "oben \(camera.topLevel), offen \(camera.openLevel ?? -1)"
                        camera.openSettings()
                        try? "\(before) -> \(camera.openLevel ?? -1)".write(
                            toFile: "/tmp/werwolf-kamera.txt", atomically: true, encoding: .utf8)
                    }
                },
                "werwolf.test.kamera" as CFString, nil, .deliverImmediately)
        #endif
        if Self.storage.isEmpty { Task { await WebImport.run(into: Self.model) } }
        Task { await VideoStore.shared.retry() }
        return true
    }

    func application(
        _ application: UIApplication, configurationForConnecting session: UISceneSession,
        options: UIScene.ConnectionOptions
    ) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = SceneDelegate.self
        return configuration
    }
}

/// iOS merkt sich Fenster über ein Update hinweg samt Namen dieser Klasse: nicht umbenennen.
final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    func sceneWillResignActive(_ scene: UIScene) { AppDelegate.model.flush() }
    func sceneDidEnterBackground(_ scene: UIScene) { AppDelegate.model.flush() }
}

enum AppFolder {
    /// Ablage für Spielerliste und Spielstand. Bildschirmtests geben eigene Daten vor.
    static var url: URL {
        #if DEBUG
            let environment = ProcessInfo.processInfo.environment
            if let test = environment["WERWOLF_TEST"] {
                let folder = FileManager.default.temporaryDirectory.appending(path: "test-\(test)")
                try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                for (key, file) in [("WERWOLF_ROSTER", "roster.json"), ("WERWOLF_SESSION", "session.json")] {
                    if let json = environment[key] { try? Data(json.utf8).write(to: folder.appending(path: file)) }
                }
                return folder
            }
        #endif
        return URL.applicationSupportDirectory.appending(path: "Werwolf")
    }
}

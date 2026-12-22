import SwiftUI
import UIKit
import WerwolfKit

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var model: AppModel?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        let storage = Storage(directory: AppFolder.url)
        let importsWebData = storage.isEmpty
        let model = AppModel(storage: storage)
        self.model = model
        #if DEBUG
            if ProcessInfo.processInfo.environment["WERWOLF_RESUME"] == "1" { model.resume() }
        #endif

        let window = UIWindow(windowScene: scene)
        window.backgroundColor = UIColor(red: 0x0E / 255, green: 0x3F / 255, blue: 0x4C / 255, alpha: 1)
        window.rootViewController = AppHostingController(rootView: RootView(model: model))
        window.addGestureRecognizer(TwoFingerTapRecognizer { CameraModel.shared.openSettings() })
        window.makeKeyAndVisible()
        self.window = window

        if importsWebData { Task { await WebImport.run(into: model) } }
    }

    func sceneWillResignActive(_ scene: UIScene) {
        model?.flush()
    }

    func sceneDidEnterBackground(_ scene: UIScene) {
        model?.flush()
    }
}

/// Schaltet die iOS-Bearbeitungsleiste (Rückgängig/Ausschneiden/Kopieren …) ab,
/// die sonst bei Gesten mit drei Fingern erscheint.
final class AppHostingController: UIHostingController<RootView> {
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }
}

enum AppFolder {
    /// Ablage für Spielerliste und Spielstand. Bildschirmtests geben eigene Daten vor.
    @MainActor static var url: URL {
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

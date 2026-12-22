import SwiftUI
import UIKit
import WerwolfKit

@main
struct WerwolfApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        WindowGroup {
            AppView(model: AppDelegate.model).ignoresSafeArea()
        }
    }
}

/// Bettet die Oberfläche in einen eigenen Controller, weil sich zwei Dinge nur dort einstellen lassen:
/// die abgeschaltete Bearbeitungsleiste und die Kamera-Geste für das ganze Fenster.
private struct AppView: UIViewControllerRepresentable {
    let model: AppModel

    func makeUIViewController(context: Context) -> AppHostingController {
        AppHostingController(rootView: RootView(model: model))
    }

    func updateUIViewController(_ controller: AppHostingController, context: Context) {}
}

private final class AppHostingController: UIHostingController<RootView> {
    private var gesture: TwoFingerTapRecognizer?

    /// Schaltet die iOS-Bearbeitungsleiste (Rückgängig/Ausschneiden/Kopieren …) ab,
    /// die sonst bei Gesten mit drei Fingern erscheint.
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration { .none }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        guard gesture == nil, let window = view.window else { return }
        let gesture = TwoFingerTapRecognizer { CameraModel.shared.openSettings() }
        window.addGestureRecognizer(gesture)
        // hinter Blättern schwarz wie bei iOS üblich
        window.backgroundColor = .black
        self.gesture = gesture
    }
}

import SwiftUI

/// Kamera-Einstellungen (öffnen mit 2 Fingern, 3× tippen – nur wenn keine Aufnahme läuft)
struct CameraSheet: View {
    @Environment(CameraModel.self) private var camera
    @State private var qualities: [VideoPreset]?
    @State private var diagnostics: String?
    @State private var denied = CameraTools.accessDenied

    var body: some View {
        @Bindable var camera = camera
        SheetView(title: "Kamera") {
            if denied {
                Notice(
                    ok: false,
                    text: "Kein Zugriff auf Kamera, Mikrofon oder Fotos. Bitte in den iPhone-Einstellungen erlauben.")
            }
            SectionTitle("Kamera", top: 4)
            Segmented(
                label: "Kamera", items: CameraModel.Camera.allCases.map { .init(value: $0, label: $0.label) },
                selection: camera.camera
            ) { camera.camera = $0 }

            SectionTitle("Qualität")
            quality
            Hint(help)

            if let diagnostics {
                SectionTitle("Letzte Aufnahme (Diagnose)")
                LogBox(text: diagnostics, size: 14)
            }

            SectionTitle("Start und Stopp")
            Hint(
                "Mit der Action-Taste: iPhone-Einstellungen → Action-Taste → „Kurzbefehl“ → App „Werwölfe“ → „Aufnahme“. Start = 1× Vibration, Stopp = 2× Vibration. Verlässt du die App, wird gespeichert und die Aufnahme endet."
            )
        }
        .task(id: camera.camera) {
            qualities = nil
            let found = await VideoRecorder.shared.formats(for: camera.camera)
            guard !Task.isCancelled else { return }
            qualities = found
            // Nicht unterstützte Qualität automatisch auf die beste mögliche setzen
            if let best = found.last, !found.contains(where: { $0.id == camera.quality }) { camera.quality = best.id }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            denied = CameraTools.accessDenied
        }
        .task { diagnostics = await VideoRecorder.shared.diagnostics() }
    }

    @ViewBuilder private var quality: some View {
        if let qualities {
            if qualities.isEmpty {
                Hint("Mit dieser Kamera-Auswahl kann dieses iPhone nicht aufnehmen.")
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(qualities) { q in
                        PickTile(
                            label: q.label, isOn: camera.quality == q.id, minHeight: 52, size: TextSize.sub
                        ) { camera.quality = q.id }
                    }
                }
            }
        } else {
            HStack(spacing: 8) {
                Icon(name: "sanduhr", emoji: "⏳", size: 28)
                Text("Kamera wird geprüft …")
            }
            .font(.nunito(.bold, TextSize.sub))
            .opacity(0.8)
            .leading()
            .padding(.top, 8)
        }
    }

    private var help: String {
        let text =
            switch camera.camera {
            case .both: "Beide: vorne und hinten werden als zwei getrennte Videos gespeichert. "
            case .front: "Vorne wird automatisch der weiteste Bildausschnitt benutzt. "
            case .back:
                "Hinten während der Aufnahme: Leiser-Taste = 0,5×, Lauter-Taste = 1× (1× bzw. 2× leichtes Tippen). Bei 4K/120 schaltet Leiser auf 4K/60 mit 0,5× um und Lauter zurück auf 4K/120 – jeweils als neue Datei. "
            }
        return text + "Videos landen automatisch in Fotos, alle 10 Minuten als neue Datei."
    }
}

extension EnvironmentValues {
    /// 0 = Bildschirm, 1 = Blatt darüber …
    @Entry var sheetLevel = 0
}

/// Öffnet die Kamera-Einstellungen über dem, was gerade zu sehen ist (auch über einem offenen Blatt)
private struct CameraSheetHost: ViewModifier {
    @Environment(\.sheetLevel) private var level
    @Environment(CameraModel.self) private var camera

    func body(content: Content) -> some View {
        content
            .sheet(
                isPresented: Binding(
                    get: { camera.openLevel == level },
                    set: { if !$0, camera.openLevel == level { camera.openLevel = nil } })
            ) {
                CameraSheet()
            }
            .onAppear { camera.topLevel = max(camera.topLevel, level) }
            .onDisappear { if level > 0, camera.topLevel == level { camera.topLevel = level - 1 } }
    }
}

extension View {
    func cameraSheetHost() -> some View { modifier(CameraSheetHost()) }
}

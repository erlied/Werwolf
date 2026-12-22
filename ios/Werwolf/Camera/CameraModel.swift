import Foundation
import Observation

/// Kamera-Einstellungen und Aufnahme-Zustand für die Oberfläche. Gespeichert in UserDefaults
/// (gleiche Schlüssel wie bisher), dort liest sie auch die Action-Taste.
@MainActor
@Observable
final class CameraModel {
    enum Camera: String, CaseIterable, Sendable {
        case front, back, both

        var label: String {
            switch self {
            case .front: "Vorne"
            case .back: "Hinten"
            case .both: "Beide"
            }
        }
    }

    static let shared = CameraModel()

    private static let unlockCode = "0300"

    private(set) var unlocked: Bool
    var camera: Camera {
        didSet { UserDefaults.standard.set(camera.rawValue, forKey: Keys.camera) }
    }
    var quality: String {
        didSet { UserDefaults.standard.set(quality, forKey: Keys.quality) }
    }

    /// Läuft gerade eine Aufnahme? Meldet der Recorder.
    var isRecording = false {
        didSet { ScreenAwake.set(.recording, isRecording) }
    }

    /// Ebene, über der die Einstellungen gerade offen sind
    var openHost: UUID?
    /// Offene Ebenen von unten nach oben: Bildschirm, Blätter, Rückfrage
    @ObservationIgnored private var hosts: [UUID] = []

    private enum Keys {
        static let camera = "werwolf.camera"
        static let quality = "werwolf.quality"
        static let unlocked = "werwolf.unlocked"
    }

    private init() {
        let defaults = UserDefaults.standard
        unlocked = defaults.bool(forKey: Keys.unlocked)
        camera = defaults.string(forKey: Keys.camera).flatMap(Camera.init) ?? .back
        quality = defaults.string(forKey: Keys.quality) ?? "4k30"
    }

    /// Prüft den Code und schaltet die Kamera dauerhaft frei
    func unlock(_ code: String) -> Bool {
        guard code.trimmingCharacters(in: .whitespacesAndNewlines) == Self.unlockCode else { return false }
        UserDefaults.standard.set(true, forKey: Keys.unlocked)
        unlocked = true
        return true
    }

    /// Zwei Finger, dreimal getippt: nur nach Freischaltung und nicht während einer Aufnahme
    func openSettings() {
        guard unlocked, !isRecording else { return }
        if let openHost, hosts.contains(openHost) { return }
        openHost = hosts.last
    }

    func hostAppeared(_ id: UUID) {
        if !hosts.contains(id) { hosts.append(id) }
    }

    func hostDisappeared(_ id: UUID) {
        hosts.removeAll { $0 == id }
    }
}

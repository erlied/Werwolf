import UIKit

/// Kurzes Feedback für Tippen und Bestätigen. Während einer Aufnahme still, damit das Mikrofon nichts hört.
@MainActor
enum Haptics {
    /// Bedeutungen (immer gleich verwenden)
    enum Kind {
        /// Auswahl ändert sich (Spieler antippen, Schalter)
        case selection
        /// etwas rastet ein (Karte aufgedeckt, Ziehen beginnt)
        case light
        /// Schritt bestätigt
        case medium
        /// Spielende
        case success
    }

    private static let selection = UISelectionFeedbackGenerator()
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let notification = UINotificationFeedbackGenerator()

    static func play(_ kind: Kind) {
        guard !CameraModel.shared.isRecording else { return }
        switch kind {
        case .selection:
            selection.selectionChanged()
            selection.prepare()
        case .light:
            light.impactOccurred()
            light.prepare()
        case .medium:
            medium.impactOccurred()
            medium.prepare()
        case .success: notification.notificationOccurred(.success)
        }
    }
}

/// Lässt den Bildschirm an, solange es einen Grund dafür gibt
@MainActor
enum ScreenAwake {
    enum Reason { case game, recording }

    private static var reasons: Set<Reason> = []

    static func set(_ reason: Reason, _ on: Bool) {
        if on { reasons.insert(reason) } else { reasons.remove(reason) }
        UIApplication.shared.isIdleTimerDisabled = !reasons.isEmpty
    }
}

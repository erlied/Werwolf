import AVFoundation
import MediaPlayer
import UIKit

/// Erkennt Leiser/Lauter über Änderungen der Systemlautstärke und setzt sie sofort zurück.
/// Zwei Wege gleichzeitig (Beobachten der Lautstärke und die iOS-Mitteilung „SystemVolumeDidChange“),
/// ein unsichtbarer MPVolumeView unterdrückt dabei die Lautstärke-Anzeige von iOS.
@MainActor
final class VolumeButtonWatcher {
    private var observation: NSKeyValueObservation?
    private var notificationToken: NSObjectProtocol?
    private let volumeView = MPVolumeView(frame: CGRect(x: -3000, y: -3000, width: 10, height: 10))
    private var baseline: Float = 0.5
    private var original: Float = 0.5
    private var lastHandled = Date.distantPast
    private var onDown: (() -> Void)?
    private var onUp: (() -> Void)?
    // Diagnose
    private var started = false
    private var kvoEvents = 0
    private var notificationEvents = 0

    var diagnostics: String {
        started
            ? "ja (Start-Lautstärke \(Int(original * 100)) %, Beobachtung: \(kvoEvents)×, Mitteilungen: \(notificationEvents)×)"
            : "nein"
    }

    func start(in view: UIView, onDown: @escaping () -> Void, onUp: @escaping () -> Void) {
        stop()
        self.onDown = onDown
        self.onUp = onUp
        started = true
        kvoEvents = 0
        notificationEvents = 0
        volumeView.alpha = 0.01
        view.addSubview(volumeView)
        UIApplication.shared.beginReceivingRemoteControlEvents()
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(true)
        original = session.outputVolume
        // genug Abstand nach oben und unten, damit jeder Tastendruck eine Änderung auslöst
        baseline = min(max(original, 0.25), 0.75)
        if abs(baseline - original) > 0.001 { setSystemVolume(baseline) }
        observation = session.observe(\.outputVolume, options: [.new]) { @Sendable [weak self] _, change in
            // iOS meldet auch abseits des Haupt-Threads
            guard let v = change.newValue else { return }
            Task { @MainActor in
                self?.kvoEvents += 1
                self?.handle(v)
            }
        }
        notificationToken = NotificationCenter.default.addObserver(
            forName: Notification.Name("SystemVolumeDidChange"), object: nil, queue: .main
        ) { [weak self] note in
            guard let info = note.userInfo else { return }
            if let reason = info["Reason"] as? String, reason != "ExplicitVolumeChange" { return }
            guard let v = (info["Volume"] as? NSNumber)?.floatValue else { return }
            MainActor.assumeIsolated {
                self?.notificationEvents += 1
                self?.handle(v)
            }
        }
    }

    private func handle(_ v: Float) {
        if abs(v - baseline) < 0.01 { return } // eigenes Zurücksetzen
        // beide Wege melden denselben Druck – nur einmal auswerten
        if Date().timeIntervalSince(lastHandled) < 0.25 { return }
        lastHandled = Date()
        if v < baseline { onDown?() } else { onUp?() }
        setSystemVolume(baseline)
    }

    func stop() {
        guard observation != nil || notificationToken != nil else { return }
        observation = nil
        if let t = notificationToken { NotificationCenter.default.removeObserver(t) }
        notificationToken = nil
        setSystemVolume(original)
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            // inzwischen neu gestartet? Dann bleibt der Regler
            if observation == nil { volumeView.removeFromSuperview() }
        }
    }

    private func setSystemVolume(_ v: Float) {
        guard let slider = volumeView.subviews.compactMap({ $0 as? UISlider }).first else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(50))
            slider.value = v
        }
    }
}

@preconcurrency import AVFoundation
import Photos
import UIKit

/// Nimmt mit der Kamera auf, während die App bedient wird.
/// Alle 10 Minuten wird eine Datei in Fotos gespeichert und nahtlos weiter aufgenommen.
/// Bei einer Unterbrechung (App verlassen, Anruf) wird gespeichert und gestoppt.
final class VideoRecorder: NSObject, AVCaptureFileOutputRecordingDelegate, @unchecked Sendable {
    static let shared = VideoRecorder()

    /// Aller Zustand unten gehört zu dieser Warteschlange
    private let queue = DispatchQueue(label: "werwolf.recorder")
    private let segmentSeconds: Double = 600

    // Einzelkamera
    private let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    // Beide Kameras
    private var dual: DualRecorder?
    /// Hintere Kamera mit 0,5×/1×-Zoom über die Lautstärketasten (nur Einzelkamera hinten)
    private var zoomDevice: AVCaptureDevice?
    /// Lautstärketasten (ohne die Action-Taste abzufangen)
    @MainActor private lazy var volumeButtons = VolumeButtonWatcher()
    /// Gewählte Qualität hinten und – falls sie mit Ultraweitwinkel nicht geht – die Qualität für 0,5×
    private var backBase: VideoPreset?
    private var halfPreset: VideoPreset?
    /// true: Qualität geht mit Ultraweitwinkel, Zoom ohne Unterbrechung
    private var smoothZoom = false
    private var isHalf = false
    private var pendingHalf: Bool?
    /// Diagnose für die Kamera-Einstellungen: Zoom-Status und empfangene Tastendrücke
    private var zoomInfo = "Noch keine Aufnahme"
    private var zoomPresses = 0

    /// Nutzer will aufnehmen (bleibt beim Wechsel zwischen zwei Teil-Dateien gesetzt)
    private var wantRecording = false
    private var segmentTimer: DispatchSourceTimer?

    override private init() {
        super.init()
        let center = NotificationCenter.default
        for name in [
            AVCaptureSession.wasInterruptedNotification, AVCaptureSession.runtimeErrorNotification,
            UIApplication.didEnterBackgroundNotification,
        ] {
            center.addObserver(self, selector: #selector(handleInterruption), name: name, object: nil)
        }
    }

    // MARK: Action-Taste / Kurzbefehl

    /// Startet oder stoppt, sobald die App im Vordergrund ist – die Kamera läuft nur dort.
    @MainActor func toggleWhenActive() {
        Task {
            // Die Taste hat die App gerade erst gestartet: der Kamera kurz Zeit geben
            let sinceLaunch = Date.now.timeIntervalSince(AppDelegate.launchedAt)
            if sinceLaunch < 1 { try? await Task.sleep(for: .seconds(1 - sinceLaunch)) }
            for _ in 0..<100 where UIApplication.shared.applicationState != .active {
                try? await Task.sleep(for: .milliseconds(50))
            }
            toggle()
        }
    }

    @MainActor private func toggle() {
        let model = CameraModel.shared
        guard model.unlocked else { return CameraTools.vibrate(times: 3) }
        let camera = model.camera.rawValue
        let quality = model.quality
        queue.async {
            if self.wantRecording {
                self.stopAll()
            } else {
                Task { await self.beginRecording(camera: camera, presetId: quality) }
            }
        }
    }

    // MARK: Auskunft für die Einstellungen

    /// Qualitäten, die dieses iPhone mit der Kamera-Auswahl aufnehmen kann
    func formats(for camera: CameraModel.Camera) async -> [VideoPreset] {
        await withCheckedContinuation { done in
            DispatchQueue.global(qos: .userInitiated).async { done.resume(returning: Self.supported(camera)) }
        }
    }

    private static func supported(_ camera: CameraModel.Camera) -> [VideoPreset] {
        if camera == .both {
            guard AVCaptureMultiCamSession.isMultiCamSupported,
                  let back = CameraTools.device(.back), let front = CameraTools.device(.front) else { return [] }
            return videoPresets.filter {
                CameraTools.format(back, $0, multiCam: true) != nil && CameraTools.format(front, $0, multiCam: true) != nil
            }
        }
        guard let device = CameraTools.device(camera == .front ? .front : .back) else { return [] }
        let zoom = camera == .front ? nil : CameraTools.backZoomDevice()
        return videoPresets.filter { p in
            CameraTools.format(device, p) != nil || (zoom.map { CameraTools.format($0, p) != nil } ?? false)
        }
    }

    /// Diagnose der letzten Aufnahme (Zoom-Status, empfangene Lautstärketasten)
    @MainActor func diagnostics() async -> String {
        let (zoom, presses) = await withCheckedContinuation { done in
            queue.async { done.resume(returning: (self.zoomInfo, self.zoomPresses)) }
        }
        return """
            Zoom: \(zoom)
            Lautstärketasten empfangen: \(presses)×
            Tasten-Erkennung gestartet: \(volumeButtons.diagnostics)
            """
    }

    // MARK: Aufnahme

    /// Bestes unterstütztes Format, falls das gewünschte mit dieser Kamera nicht geht
    private func supportedPreset(camera: String, presetId: String) -> VideoPreset {
        let wanted = videoPresets.first { $0.id == presetId } ?? videoPresets[2]
        let ok: (VideoPreset) -> Bool = { p in
            if camera == "both" {
                guard let b = CameraTools.device(.back), let f = CameraTools.device(.front) else { return false }
                return CameraTools.format(b, p, multiCam: true) != nil && CameraTools.format(f, p, multiCam: true) != nil
            }
            guard let d = CameraTools.device(camera == "front" ? .front : .back) else { return false }
            return CameraTools.format(d, p) != nil
        }
        if ok(wanted) { return wanted }
        return videoPresets.last(where: ok) ?? videoPresets[0]
    }

    private func beginRecording(camera: String, presetId: String) async {
        let preset = supportedPreset(camera: camera, presetId: presetId)
        guard await CameraTools.requestAccess() else { return }
        self.queue.async {
            if self.wantRecording { return }
            do {
                if camera == "both" {
                    let d = try DualRecorder(preset: preset) { [weak self] url in self?.save(url) }
                    self.dual = d
                    d.start()
                } else {
                    try self.configureSingle(position: camera == "front" ? .front : .back, preset: preset)
                    if !self.session.isRunning { self.session.startRunning() }
                    self.output.startRecording(to: CameraTools.tempURL(camera), recordingDelegate: self)
                }
            } catch {
                self.dual = nil
                DispatchQueue.main.async { CameraTools.vibrate(times: 3) }
                return
            }
            self.wantRecording = true
            self.isHalf = false
            self.pendingHalf = nil
            self.zoomPresses = 0
            if camera != "back" { self.zoomInfo = "Kein Zoom bei Kamera „\(camera == "front" ? "vorne" : "beide")“" }
            // iOS schaltet Vibrationen während Mikrofon-Aufnahmen sonst stumm
            try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(true)
            if camera == "back" {
                DispatchQueue.main.async { self.startVolumeButtons() }
            }
            self.startTimer()
            DispatchQueue.main.async {
                CameraModel.shared.isRecording = true
                CameraTools.vibrate(times: 1)
            }
        }
    }

    // MARK: Ablauf

    @objc private func handleInterruption(_ note: Notification) {
        queue.async {
            if self.wantRecording { self.stopAll() }
        }
    }

    /// Nur auf `queue` aufrufen.
    private func stopAll() {
        guard wantRecording else { return }
        wantRecording = false
        segmentTimer?.cancel()
        segmentTimer = nil
        pendingHalf = nil
        if let d = dual {
            d.stop()
            dual = nil
        } else if output.isRecording {
            output.stopRecording()
        } else if session.isRunning {
            session.stopRunning()
        }
        DispatchQueue.main.async {
            self.volumeButtons.stop()
            CameraModel.shared.isRecording = false
            CameraTools.vibrate(times: 2)
        }
    }

    private func startTimer() {
        segmentTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + segmentSeconds, repeating: segmentSeconds)
        timer.setEventHandler { [weak self] in
            guard let self = self, self.wantRecording else { return }
            if let d = self.dual {
                d.rollSegment()
            } else if self.output.isRecording {
                // Teil-Datei beenden; der Delegate startet sofort die nächste
                self.output.stopRecording()
            }
        }
        timer.resume()
        segmentTimer = timer
    }

    func fileOutput(
        _ output: AVCaptureFileOutput,
        didFinishRecordingTo outputFileURL: URL,
        from connections: [AVCaptureConnection],
        error: Error?
    ) {
        if FileManager.default.fileExists(atPath: outputFileURL.path) {
            save(outputFileURL)
        }
        queue.async {
            if self.wantRecording && self.dual == nil {
                // Umschalten 4K/120 (1×) ↔ 4K/60 (0,5×): zwischen zwei Dateien neu einrichten
                if let half = self.pendingHalf, let base = self.backBase {
                    self.pendingHalf = nil
                    do {
                        try self.configureSingle(position: .back, preset: base, half: half)
                        self.isHalf = half
                        DispatchQueue.main.async { CameraTools.tap(times: half ? 1 : 2) }
                    } catch {
                        self.zoomInfo = "Umschalten fehlgeschlagen: \(error.localizedDescription)"
                    }
                }
                self.output.startRecording(to: CameraTools.tempURL("cam"), recordingDelegate: self)
            } else if !self.wantRecording && self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    private func save(_ url: URL) {
        Task {
            // Hält die App am Leben, falls sie gerade verlassen wird
            let background = await BackgroundTime("werwolf-save")
            await Self.addToPhotos(url)
            try? FileManager.default.removeItem(at: url)
            await background.end()
        }
    }

    private static func addToPhotos(_ url: URL) async {
        try? await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }
    }

    // MARK: Zoom mit den Lautstärketasten (leiser = 0,5×, lauter = 1×)

    @MainActor private func startVolumeButtons() {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let view = scenes.first?.windows.first else { return }
        volumeButtons.start(in: view, onDown: { [weak self] in self?.setZoom(half: true) },
                            onUp: { [weak self] in self?.setZoom(half: false) })
    }

    private func setZoom(half: Bool) {
        queue.async {
            self.zoomPresses += 1
            guard self.wantRecording, self.dual == nil, self.backBase != nil else { return }
            if half == self.isHalf {
                DispatchQueue.main.async { CameraTools.tap(times: half ? 1 : 2) }
                return
            }
            if self.smoothZoom, let z = self.zoomDevice, let levels = CameraTools.zoomLevels(z) {
                do {
                    try z.lockForConfiguration()
                    z.ramp(toVideoZoomFactor: half ? levels.half : levels.one, withRate: 8)
                    z.unlockForConfiguration()
                } catch {
                    self.zoomInfo = "Zoom-Fehler: \(error.localizedDescription)"
                    return
                }
                self.isHalf = half
                DispatchQueue.main.async { CameraTools.tap(times: half ? 1 : 2) }
            } else if self.halfPreset != nil, self.pendingHalf == nil, self.output.isRecording {
                // Datei beenden; der Delegate schaltet um und nimmt sofort weiter auf
                self.pendingHalf = half
                self.output.stopRecording()
            }
        }
    }

    // MARK: Einzelkamera einrichten

    private func configureSingle(position: AVCaptureDevice.Position, preset: VideoPreset, half: Bool = false) throws {
        zoomDevice = nil
        smoothZoom = false
        halfPreset = nil
        backBase = position == .back ? preset : nil
        var chosen: (AVCaptureDevice, AVCaptureDevice.Format)?
        var usedPreset = preset
        var zoomTarget: CGFloat?
        if position == .back, let z = CameraTools.backZoomDevice(), let levels = CameraTools.zoomLevels(z) {
            if let f = CameraTools.format(z, preset) {
                // Qualität geht mit Ultraweitwinkel: Zoom ohne Unterbrechung
                chosen = (z, f)
                zoomDevice = z
                smoothZoom = true
                zoomTarget = half ? levels.half : levels.one
                zoomInfo = "Zoom ohne Unterbrechung bei \(preset.id)"
            } else if let hp = videoPresets.filter({ $0.fps <= preset.fps && $0.width <= preset.width })
                        .reversed().first(where: { CameraTools.format(z, $0) != nil }) {
                // z. B. 4K/120: 1× mit der normalen Kamera, 0,5× schaltet auf 4K/60 um (neue Datei)
                halfPreset = hp
                zoomInfo = "\(preset.id) mit 1×, Leiser schaltet auf \(hp.id) mit 0,5× um"
                if half, let f = CameraTools.format(z, hp) {
                    chosen = (z, f)
                    zoomDevice = z
                    usedPreset = hp
                    zoomTarget = levels.half
                }
            } else {
                zoomInfo = "Ultraweitwinkel: keine passende Qualität"
            }
        } else if position == .back {
            zoomInfo = "Kein Ultraweitwinkel-System gefunden"
        }
        if chosen == nil, let d = CameraTools.device(position), let f = CameraTools.format(d, preset) {
            chosen = (d, f)
        }
        guard let pick = chosen else {
            throw RecorderError("\(preset.id) wird von dieser Kamera nicht unterstützt")
        }
        let device = pick.0
        let format = pick.1

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.inputs.forEach { session.removeInput($0) }

        let videoInput = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(videoInput) else { throw RecorderError("Kamera-Eingang nicht möglich") }
        session.addInput(videoInput)

        if let mic = AVCaptureDevice.default(for: .audio),
           let audioInput = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(audioInput) {
            session.addInput(audioInput)
        }

        if !session.outputs.contains(output) {
            guard session.canAddOutput(output) else { throw RecorderError("Video-Ausgabe nicht möglich") }
            session.addOutput(output)
        }

        try CameraTools.apply(device, format, fps: usedPreset.fps)
        if let z = zoomDevice, let target = zoomTarget {
            try z.lockForConfiguration()
            z.videoZoomFactor = target
            z.unlockForConfiguration()
        }

        // Fotos zeigt 120-fps-Videos sonst als Slo-Mo: wie die Apple-Kamera als normales Video kennzeichnen
        let fullRate = AVMutableMetadataItem()
        fullRate.identifier = AVMetadataIdentifier(rawValue: "mdta/com.apple.quicktime.full-frame-rate-playback-intent")
        fullRate.value = NSNumber(value: Int8(1))
        fullRate.dataType = kCMMetadataBaseDataType_SInt8 as String
        output.metadata = [fullRate]

        if let conn = output.connection(with: .video) {
            if output.availableVideoCodecTypes.contains(.hevc) {
                output.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: conn)
            }
            CameraTools.portrait(conn)
            if conn.isVideoStabilizationSupported {
                conn.preferredVideoStabilizationMode = .standard
            }
        }
    }
}

/// Zusätzliche Zeit im Hintergrund, bis `end()` gerufen wird oder iOS sie beendet
@MainActor
private final class BackgroundTime {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in self?.end() }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

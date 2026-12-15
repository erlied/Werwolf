import SwiftUI
import Capacitor
import AVFoundation
import Photos
import UIKit
import AppIntents
import AVKit

public struct CapacitorView: UIViewControllerRepresentable {
    public func makeUIViewController(context: Context) -> CAPBridgeViewController {
        AppBridgeViewController()
    }

    public func updateUIViewController(_ vc: CAPBridgeViewController, context: Context) {}
}

/// Registriert das eigene Aufnahme-Plugin beim Start der Web-Oberfläche.
class AppBridgeViewController: CAPBridgeViewController {
    override open func capacitorDidLoad() {
        bridge?.registerPluginInstance(RecorderPlugin())
    }

    /// Schaltet die iOS-Bearbeitungsleiste (Rückgängig/Ausschneiden/Kopieren …) ab,
    /// die sonst bei Gesten mit drei Fingern erscheint.
    override var editingInteractionConfiguration: UIEditingInteractionConfiguration {
        .none
    }
}

// MARK: - Videoformate

struct VideoPreset {
    let id: String
    let width: Int32
    let height: Int32
    let fps: Double
}

let videoPresets: [VideoPreset] = [
    VideoPreset(id: "1080p30", width: 1920, height: 1080, fps: 30),
    VideoPreset(id: "1080p60", width: 1920, height: 1080, fps: 60),
    VideoPreset(id: "4k30", width: 3840, height: 2160, fps: 30),
    VideoPreset(id: "4k60", width: 3840, height: 2160, fps: 60),
    VideoPreset(id: "4k120", width: 3840, height: 2160, fps: 120),
]

enum CameraTools {
    static func device(_ position: AVCaptureDevice.Position) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
    }

    /// Passendes Format; bei mehreren das mit dem weitesten Bildwinkel (Frontkamera: „herausgezoomt“).
    static func format(_ device: AVCaptureDevice, _ preset: VideoPreset, multiCam: Bool = false) -> AVCaptureDevice.Format? {
        let matching = device.formats.filter { f in
            let dim = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return dim.width == preset.width && dim.height == preset.height
                && f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= preset.fps }
                && (!multiCam || f.isMultiCamSupported)
        }
        let yuv = matching.filter {
            let sub = CMFormatDescriptionGetMediaSubType($0.formatDescription)
            return sub == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange || sub == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        }
        let pool = yuv.isEmpty ? matching : yuv
        return pool.max { $0.videoFieldOfView < $1.videoFieldOfView }
    }

    /// Format, Bildrate und (vorne) weitesten Zoom einstellen.
    static func apply(_ device: AVCaptureDevice, _ format: AVCaptureDevice.Format, fps: Double) throws {
        try device.lockForConfiguration()
        device.activeFormat = format
        let duration = CMTime(value: 1, timescale: CMTimeScale(fps))
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration
        if device.position == .front {
            device.videoZoomFactor = device.minAvailableVideoZoomFactor
        }
        device.unlockForConfiguration()
    }

    static func portrait(_ conn: AVCaptureConnection) {
        if #available(iOS 17.0, *) {
            if conn.isVideoRotationAngleSupported(90) { conn.videoRotationAngle = 90 }
        } else if conn.isVideoOrientationSupported {
            conn.videoOrientation = .portrait
        }
    }

    static func requestAccess() async -> Bool {
        let video = await AVCaptureDevice.requestAccess(for: .video)
        let audio = await AVCaptureDevice.requestAccess(for: .audio)
        let photos = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return video && audio && (photos == .authorized || photos == .limited)
    }

    static func tempURL(_ tag: String) -> URL {
        let name = "werwolf-\(tag)-\(Int(Date().timeIntervalSince1970 * 1000)).mov"
        return FileManager.default.temporaryDirectory.appendingPathComponent(name)
    }

    /// Hintere Kamera mit Ultraweitwinkel (für 0,5×), falls vorhanden
    static func backZoomDevice() -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)
    }

    /// Zoomfaktoren für die Anzeige „0,5×“ und „1×“ (bei Geräten mit Ultraweitwinkel ist 1× = Umschaltpunkt)
    static func zoomLevels(_ device: AVCaptureDevice) -> (half: CGFloat, one: CGFloat)? {
        guard let one = device.virtualDeviceSwitchOverVideoZoomFactors.first.map({ CGFloat(truncating: $0) }),
              one > device.minAvailableVideoZoomFactor else { return nil }
        return (device.minAvailableVideoZoomFactor, one)
    }

    /// Leichtes Tippen (Zoom) – zur Unterscheidung vom kräftigen Rütteln bei Start/Stopp
    static func tap(times: Int) {
        let gen = UIImpactFeedbackGenerator(style: .light)
        gen.prepare()
        for i in 0..<times {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.12) { gen.impactOccurred(intensity: 1.0) }
        }
    }

    static func vibrate(times: Int) {
        let gen = UIImpactFeedbackGenerator(style: .heavy)
        gen.prepare()
        for i in 0..<times {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.18) { gen.impactOccurred() }
        }
    }
}

struct RecorderError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// MARK: - Plugin

/// Nimmt mit der Kamera auf, während die App bedient wird.
/// Alle 10 Minuten wird eine Datei in Fotos gespeichert und nahtlos weiter aufgenommen.
/// Bei einer Unterbrechung (App verlassen, Anruf) wird gespeichert und gestoppt.
@objc(RecorderPlugin)
public class RecorderPlugin: CAPPlugin, CAPBridgedPlugin, AVCaptureFileOutputRecordingDelegate {
    public let identifier = "RecorderPlugin"
    public let jsName = "Recorder"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "formats", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stop", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "setConfig", returnType: CAPPluginReturnPromise),
    ]

    /// Wurde die Action-Taste gedrückt, bevor das Plugin geladen war (Kaltstart)?
    static var pendingToggle = false

    private let queue = DispatchQueue(label: "werwolf.recorder")
    private let segmentSeconds: Double = 600

    // Einzelkamera
    private let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    // Beide Kameras
    private var dual: DualRecorder?
    /// Hintere Kamera mit 0,5×/1×-Zoom über die Lautstärketasten (nur Einzelkamera hinten)
    private var zoomDevice: AVCaptureDevice?
    private var volumeInteraction: UIInteraction?
    /// Diagnose für die Kamera-Einstellungen: Zoom-Status und empfangene Tastendrücke
    private var zoomInfo = "Noch keine Aufnahme"
    private var zoomPresses = 0

    /// Nutzer will aufnehmen (bleibt beim Wechsel zwischen zwei Teil-Dateien gesetzt)
    private var wantRecording = false
    private var segmentTimer: DispatchSourceTimer?

    override public func load() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleInterruption), name: AVCaptureSession.wasInterruptedNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleInterruption), name: AVCaptureSession.runtimeErrorNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleInterruption), name: UIApplication.didEnterBackgroundNotification, object: nil)
        nc.addObserver(self, selector: #selector(handleToggleRequest), name: .werwolfToggleRecording, object: nil)
        if RecorderPlugin.pendingToggle {
            RecorderPlugin.pendingToggle = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { self.toggleFromShortcut() }
        }
        // Lautstärketasten-Abfangen einmal dauerhaft einrichten; iOS liefert die Tasten nur,
        // solange die Kamera läuft – sonst regeln sie ganz normal die Lautstärke.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { self.installVolumeZoom() }
    }

    // MARK: Action-Taste / Kurzbefehl

    @objc func setConfig(_ call: CAPPluginCall) {
        let d = UserDefaults.standard
        d.set(call.getString("camera") ?? "back", forKey: "werwolf.camera")
        d.set(call.getString("quality") ?? "4k30", forKey: "werwolf.quality")
        d.set(call.getBool("unlocked") ?? false, forKey: "werwolf.unlocked")
        call.resolve()
    }

    @objc private func handleToggleRequest(_ note: Notification) {
        RecorderPlugin.pendingToggle = false
        toggleFromShortcut()
    }

    private func toggleFromShortcut() {
        let d = UserDefaults.standard
        guard d.bool(forKey: "werwolf.unlocked") else {
            DispatchQueue.main.async { CameraTools.vibrate(times: 3) }
            return
        }
        queue.async {
            if self.wantRecording {
                self.stopAll(reason: "user")
            } else {
                let camera = d.string(forKey: "werwolf.camera") ?? "back"
                let quality = d.string(forKey: "werwolf.quality") ?? "4k30"
                Task { await self.beginRecording(camera: camera, presetId: quality, call: nil) }
            }
        }
    }

    // MARK: JS-Methoden

    @objc func formats(_ call: CAPPluginCall) {
        let camera = call.getString("camera") ?? "back"
        var ids: [String] = []
        if camera == "both" {
            if AVCaptureMultiCamSession.isMultiCamSupported,
               let back = CameraTools.device(.back), let front = CameraTools.device(.front) {
                ids = videoPresets.filter {
                    CameraTools.format(back, $0, multiCam: true) != nil && CameraTools.format(front, $0, multiCam: true) != nil
                }.map { $0.id }
            }
        } else if let device = CameraTools.device(camera == "front" ? .front : .back) {
            if camera != "front", let zoom = CameraTools.backZoomDevice(), CameraTools.zoomLevels(zoom) != nil {
                // Hinten nur Qualitäten, bei denen 0,5× möglich ist
                ids = videoPresets.filter { CameraTools.format(zoom, $0) != nil }.map { $0.id }
            } else {
                ids = videoPresets.filter { CameraTools.format(device, $0) != nil }.map { $0.id }
            }
        }
        call.resolve(["formats": ids])
    }

    @objc func status(_ call: CAPPluginCall) {
        queue.async {
            call.resolve([
                "recording": self.wantRecording,
                "zoomInfo": self.zoomInfo,
                "zoomPresses": self.zoomPresses,
                "volumeKeys": self.volumeInteraction != nil,
            ])
        }
    }

    @objc func start(_ call: CAPPluginCall) {
        let camera = call.getString("camera") ?? "back"
        let presetId = call.getString("quality") ?? "4k30"
        Task { await self.beginRecording(camera: camera, presetId: presetId, call: call) }
    }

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

    private func beginRecording(camera: String, presetId: String, call: CAPPluginCall?) async {
        let preset = supportedPreset(camera: camera, presetId: presetId)
        do {
            guard await CameraTools.requestAccess() else {
                call?.reject("Kein Zugriff auf Kamera, Mikrofon oder Fotos. Bitte in den iPhone-Einstellungen erlauben.")
                return
            }
            self.queue.async {
                if self.wantRecording {
                    call?.resolve(["recording": true])
                    return
                }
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
                    call?.reject("Kamera konnte nicht eingerichtet werden: \(error.localizedDescription)")
                    if call == nil { DispatchQueue.main.async { CameraTools.vibrate(times: 3) } }
                    return
                }
                self.wantRecording = true
                self.zoomPresses = 0
                if camera != "back" { self.zoomInfo = "Kein Zoom bei Kamera „\(camera == "front" ? "vorne" : "beide")“" }
                // iOS schaltet Vibrationen während Mikrofon-Aufnahmen sonst stumm
                try? AVAudioSession.sharedInstance().setAllowHapticsAndSystemSoundsDuringRecording(true)
                DispatchQueue.main.async { self.installVolumeZoom() }
                self.startTimer()
                DispatchQueue.main.async {
                    UIApplication.shared.isIdleTimerDisabled = true
                    CameraTools.vibrate(times: 1)
                }
                self.notifyListeners("state", data: ["recording": true])
                call?.resolve(["recording": true])
            }
        }
    }

    @objc func stop(_ call: CAPPluginCall) {
        queue.async {
            self.stopAll(reason: "user")
            call.resolve(["recording": false])
        }
    }

    // MARK: Ablauf

    @objc private func handleInterruption(_ note: Notification) {
        queue.async {
            if self.wantRecording { self.stopAll(reason: "interrupted") }
        }
    }

    /// Nur auf `queue` aufrufen.
    private func stopAll(reason: String) {
        guard wantRecording else { return }
        wantRecording = false
        segmentTimer?.cancel()
        segmentTimer = nil
        if let d = dual {
            d.stop()
            dual = nil
        } else if output.isRecording {
            output.stopRecording()
        } else if session.isRunning {
            session.stopRunning()
        }
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = false
            CameraTools.vibrate(times: 2)
        }
        notifyListeners("state", data: ["recording": false, "reason": reason])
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

    public func fileOutput(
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
                self.output.startRecording(to: CameraTools.tempURL("cam"), recordingDelegate: self)
            } else if !self.wantRecording && self.session.isRunning {
                self.session.stopRunning()
            }
        }
    }

    private func save(_ url: URL) {
        var task = UIBackgroundTaskIdentifier.invalid
        DispatchQueue.main.async {
            task = UIApplication.shared.beginBackgroundTask(withName: "werwolf-save") {
                UIApplication.shared.endBackgroundTask(task)
            }
        }
        PHPhotoLibrary.shared().performChanges({
            PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL: url)
        }) { ok, error in
            try? FileManager.default.removeItem(at: url)
            self.notifyListeners("saved", data: ["ok": ok, "error": error?.localizedDescription ?? ""])
            DispatchQueue.main.async {
                if task != .invalid { UIApplication.shared.endBackgroundTask(task) }
            }
        }
    }

    // MARK: Zoom mit den Lautstärketasten (leiser = 0,5×, lauter = 1×)

    private func installVolumeZoom() {
        guard volumeInteraction == nil, let view = bridge?.viewController?.view else { return }
        if #available(iOS 17.2, *) {
            let interaction = AVCaptureEventInteraction(
                primary: { [weak self] event in
                    if event.phase == .began { self?.setZoom(half: true) }
                },
                secondary: { [weak self] event in
                    if event.phase == .began { self?.setZoom(half: false) }
                }
            )
            interaction.isEnabled = true
            view.addInteraction(interaction)
            volumeInteraction = interaction
        }
    }

    private func setZoom(half: Bool) {
        queue.async {
            self.zoomPresses += 1
            guard self.wantRecording, let z = self.zoomDevice, let levels = CameraTools.zoomLevels(z) else { return }
            do {
                try z.lockForConfiguration()
                z.ramp(toVideoZoomFactor: half ? levels.half : levels.one, withRate: 8)
                z.unlockForConfiguration()
            } catch {
                self.zoomInfo = "Zoom-Fehler: \(error.localizedDescription)"
                return
            }
            // 0,5× = 1× leicht tippen, 1× = 2× leicht tippen
            DispatchQueue.main.async { CameraTools.tap(times: half ? 1 : 2) }
        }
    }

    // MARK: Einzelkamera einrichten

    private func configureSingle(position: AVCaptureDevice.Position, preset: VideoPreset) throws {
        zoomDevice = nil
        // Hinten bevorzugt das Kamera-System mit Ultraweitwinkel (für 0,5×), sonst die normale Kamera
        var chosen: (AVCaptureDevice, AVCaptureDevice.Format)?
        var usedPreset = preset
        if position == .back, let z = CameraTools.backZoomDevice(), let levels = CameraTools.zoomLevels(z) {
            // Geht die Qualität mit Ultraweitwinkel nicht (z. B. 4K/120), automatisch die beste darunter nehmen
            let candidates = [preset] + videoPresets.filter { $0.fps <= preset.fps && $0.width <= preset.width }.reversed()
            if let p = candidates.first(where: { CameraTools.format(z, $0) != nil }), let f = CameraTools.format(z, p) {
                chosen = (z, f)
                zoomDevice = z
                usedPreset = p
                zoomInfo = "Zoom bereit bei \(p.id) (0,5× = \(levels.half), 1× = \(levels.one))"
            }
        }
        if chosen == nil {
            if position == .back {
                zoomInfo = CameraTools.backZoomDevice() == nil ? "Kein Ultraweitwinkel-System gefunden" : "Ultraweitwinkel: keine passende Qualität"
            }
            if let d = CameraTools.device(position), let f = CameraTools.format(d, preset) {
                chosen = (d, f)
            }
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
        if let z = zoomDevice, let levels = CameraTools.zoomLevels(z) {
            try z.lockForConfiguration()
            z.videoZoomFactor = levels.one
            z.unlockForConfiguration()
        }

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

// MARK: - Beide Kameras gleichzeitig (zwei getrennte Videos)

/// Schreibt eine Teil-Datei für eine Kamera (Video + Ton).
final class SegmentWriter {
    let url: URL
    private let writer: AVAssetWriter
    private let video: AVAssetWriterInput
    private let audio: AVAssetWriterInput?
    private var started = false

    init(url: URL, videoSettings: [String: Any]?, audioSettings: [String: Any]?) throws {
        self.url = url
        try? FileManager.default.removeItem(at: url)
        writer = try AVAssetWriter(outputURL: url, fileType: .mov)
        video = AVAssetWriterInput(mediaType: .video, outputSettings: videoSettings)
        video.expectsMediaDataInRealTime = true
        guard writer.canAdd(video) else { throw RecorderError("Video-Spur nicht möglich") }
        writer.add(video)
        if let audioSettings = audioSettings {
            let a = AVAssetWriterInput(mediaType: .audio, outputSettings: audioSettings)
            a.expectsMediaDataInRealTime = true
            if writer.canAdd(a) {
                writer.add(a)
                audio = a
            } else {
                audio = nil
            }
        } else {
            audio = nil
        }
    }

    func appendVideo(_ sample: CMSampleBuffer) {
        if !started {
            guard writer.startWriting() else { return }
            writer.startSession(atSourceTime: CMSampleBufferGetPresentationTimeStamp(sample))
            started = true
        }
        if writer.status == .writing && video.isReadyForMoreMediaData {
            video.append(sample)
        }
    }

    func appendAudio(_ sample: CMSampleBuffer) {
        guard started, writer.status == .writing, let a = audio, a.isReadyForMoreMediaData else { return }
        a.append(sample)
    }

    func finish(_ done: @escaping (URL?) -> Void) {
        guard started, writer.status == .writing else {
            writer.cancelWriting()
            done(nil)
            return
        }
        video.markAsFinished()
        audio?.markAsFinished()
        writer.finishWriting { [self] in
            done(writer.status == .completed ? url : nil)
        }
    }
}

final class DualRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    private let session = AVCaptureMultiCamSession()
    private let backOut = AVCaptureVideoDataOutput()
    private let frontOut = AVCaptureVideoDataOutput()
    private let audioOut = AVCaptureAudioDataOutput()
    private let dataQueue = DispatchQueue(label: "werwolf.dual.data")
    private var writers: [String: SegmentWriter] = [:]
    private var recording = false
    private let onFile: (URL) -> Void

    init(preset: VideoPreset, onFile: @escaping (URL) -> Void) throws {
        self.onFile = onFile
        super.init()
        guard AVCaptureMultiCamSession.isMultiCamSupported else {
            throw RecorderError("Dieses iPhone kann nicht mit beiden Kameras gleichzeitig filmen")
        }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        try addCamera(.back, output: backOut, preset: preset)
        try addCamera(.front, output: frontOut, preset: preset)
        addMicrophone()
        if session.hardwareCost > 1.0 {
            throw RecorderError("\(preset.id) ist mit beiden Kameras zu viel für das iPhone – bitte kleinere Qualität wählen")
        }
    }

    private func addCamera(_ position: AVCaptureDevice.Position, output: AVCaptureVideoDataOutput, preset: VideoPreset) throws {
        guard let device = CameraTools.device(position) else { throw RecorderError("Kamera fehlt") }
        guard let format = CameraTools.format(device, preset, multiCam: true) else {
            throw RecorderError("\(preset.id) geht nicht mit beiden Kameras gleichzeitig")
        }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw RecorderError("Kamera-Eingang nicht möglich") }
        session.addInputWithNoConnections(input)
        guard session.canAddOutput(output) else { throw RecorderError("Video-Ausgabe nicht möglich") }
        session.addOutputWithNoConnections(output)
        output.setSampleBufferDelegate(self, queue: dataQueue)
        guard let port = input.ports(for: .video, sourceDeviceType: device.deviceType, sourceDevicePosition: position).first else {
            throw RecorderError("Kamera-Anschluss fehlt")
        }
        let conn = AVCaptureConnection(inputPorts: [port], output: output)
        guard session.canAddConnection(conn) else { throw RecorderError("Kamera-Verbindung nicht möglich") }
        session.addConnection(conn)
        CameraTools.portrait(conn)
        if position == .front, conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = true
        }
        try CameraTools.apply(device, format, fps: preset.fps)
    }

    private func addMicrophone() {
        guard let mic = AVCaptureDevice.default(for: .audio),
              let input = try? AVCaptureDeviceInput(device: mic),
              session.canAddInput(input) else { return }
        session.addInputWithNoConnections(input)
        guard session.canAddOutput(audioOut) else { return }
        session.addOutputWithNoConnections(audioOut)
        audioOut.setSampleBufferDelegate(self, queue: dataQueue)
        let port = input.ports(for: .audio, sourceDeviceType: mic.deviceType, sourceDevicePosition: .back).first
            ?? input.ports.first { $0.mediaType == .audio }
        guard let port = port else { return }
        let conn = AVCaptureConnection(inputPorts: [port], output: audioOut)
        if session.canAddConnection(conn) { session.addConnection(conn) }
    }

    private func makeWriters() -> [String: SegmentWriter] {
        let audioSettings = audioOut.recommendedAudioSettingsForAssetWriter(writingTo: .mov) as? [String: Any]
        var out: [String: SegmentWriter] = [:]
        for (key, o) in [("hinten", backOut), ("vorne", frontOut)] {
            let settings = o.recommendedVideoSettings(forVideoCodecType: .hevc, assetWriterOutputFileType: .mov)
                ?? o.recommendedVideoSettingsForAssetWriter(writingTo: .mov)
            if let w = try? SegmentWriter(url: CameraTools.tempURL(key), videoSettings: settings, audioSettings: audioSettings) {
                out[key] = w
            }
        }
        return out
    }

    func start() {
        dataQueue.sync {
            writers = makeWriters()
            recording = true
        }
        session.startRunning()
    }

    /// Aktuelle Dateien abschließen und nahtlos neue beginnen.
    func rollSegment() {
        dataQueue.async {
            let old = self.writers
            self.writers = self.makeWriters()
            old.values.forEach { $0.finish { url in if let url = url { self.onFile(url) } } }
        }
    }

    func stop() {
        dataQueue.async {
            self.recording = false
            let old = self.writers
            self.writers = [:]
            old.values.forEach { $0.finish { url in if let url = url { self.onFile(url) } } }
            DispatchQueue.global(qos: .userInitiated).async { self.session.stopRunning() }
        }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard recording else { return }
        if output === audioOut {
            writers.values.forEach { $0.appendAudio(sampleBuffer) }
        } else if output === backOut {
            writers["hinten"]?.appendVideo(sampleBuffer)
        } else if output === frontOut {
            writers["vorne"]?.appendVideo(sampleBuffer)
        }
    }
}

// MARK: - Kurzbefehl für die Action-Taste

extension Notification.Name {
    static let werwolfToggleRecording = Notification.Name("werwolfToggleRecording")
}

/// „Aufnahme“: startet oder stoppt die Videoaufnahme. In den iPhone-Einstellungen unter
/// Action-Taste → Kurzbefehl → Werwölfe → Aufnahme auswählbar.
struct ToggleRecordingIntent: AppIntent {
    static var title: LocalizedStringResource = "Aufnahme starten/stoppen"
    static var description = IntentDescription("Startet oder stoppt die Videoaufnahme der Werwolf-Runde.")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        RecorderPlugin.pendingToggle = true
        NotificationCenter.default.post(name: .werwolfToggleRecording, object: nil)
        return .result()
    }
}

struct WerwolfShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleRecordingIntent(),
            phrases: [
                "Aufnahme in \(.applicationName)",
                "\(.applicationName) Aufnahme",
            ],
            shortTitle: "Aufnahme",
            systemImageName: "record.circle"
        )
    }
}

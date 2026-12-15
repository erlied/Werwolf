import SwiftUI
import Capacitor
import AVFoundation
import Photos
import UIKit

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
}

// MARK: - Videoaufnahme

private struct VideoPreset {
    let id: String
    let width: Int32
    let height: Int32
    let fps: Double
}

private let presets: [VideoPreset] = [
    VideoPreset(id: "1080p30", width: 1920, height: 1080, fps: 30),
    VideoPreset(id: "1080p60", width: 1920, height: 1080, fps: 60),
    VideoPreset(id: "4k30", width: 3840, height: 2160, fps: 30),
    VideoPreset(id: "4k60", width: 3840, height: 2160, fps: 60),
    VideoPreset(id: "4k120", width: 3840, height: 2160, fps: 120),
]

/// Nimmt mit der Kamera auf, während die App bedient wird.
/// Speichert alle 10 Minuten eine Datei in Fotos und nimmt nahtlos weiter auf.
/// Bei einer Unterbrechung (App verlassen, Anruf, Sperre) wird gespeichert und gestoppt.
@objc(RecorderPlugin)
public class RecorderPlugin: CAPPlugin, CAPBridgedPlugin, AVCaptureFileOutputRecordingDelegate {
    public let identifier = "RecorderPlugin"
    public let jsName = "Recorder"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "formats", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "start", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "stop", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
    ]

    private let session = AVCaptureSession()
    private let output = AVCaptureMovieFileOutput()
    private let queue = DispatchQueue(label: "werwolf.recorder")
    private let segmentSeconds: Double = 600
    /// Nutzer will aufnehmen (bleibt beim Wechsel zwischen zwei Teil-Dateien gesetzt)
    private var wantRecording = false
    private var segmentTimer: DispatchSourceTimer?

    override public func load() {
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(handleInterruption), name: AVCaptureSession.wasInterruptedNotification, object: session)
        nc.addObserver(self, selector: #selector(handleInterruption), name: AVCaptureSession.runtimeErrorNotification, object: session)
        nc.addObserver(self, selector: #selector(handleInterruption), name: UIApplication.didEnterBackgroundNotification, object: nil)
    }

    // MARK: JS-Methoden

    @objc func formats(_ call: CAPPluginCall) {
        let camera = call.getString("camera") ?? "back"
        guard let device = Self.device(camera) else {
            call.resolve(["formats": []])
            return
        }
        let ids = presets.filter { Self.format(device, $0) != nil }.map { $0.id }
        call.resolve(["formats": ids])
    }

    @objc func status(_ call: CAPPluginCall) {
        queue.async { call.resolve(["recording": self.wantRecording]) }
    }

    @objc func start(_ call: CAPPluginCall) {
        let camera = call.getString("camera") ?? "back"
        let presetId = call.getString("quality") ?? "4k30"
        Task {
            guard await Self.requestAccess() else {
                call.reject("Kein Zugriff auf Kamera, Mikrofon oder Fotos. Bitte in den iPhone-Einstellungen erlauben.")
                return
            }
            self.queue.async {
                if self.wantRecording {
                    call.resolve(["recording": true])
                    return
                }
                do {
                    try self.configure(camera: camera, presetId: presetId)
                } catch {
                    call.reject("Kamera konnte nicht eingerichtet werden: \(error.localizedDescription)")
                    return
                }
                if !self.session.isRunning { self.session.startRunning() }
                self.wantRecording = true
                self.startSegment()
                self.startTimer()
                DispatchQueue.main.async {
                    UIApplication.shared.isIdleTimerDisabled = true
                    Self.vibrate(times: 1)
                }
                self.notifyListeners("state", data: ["recording": true])
                call.resolve(["recording": true])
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
        if output.isRecording {
            output.stopRecording()
        } else if session.isRunning {
            session.stopRunning()
        }
        DispatchQueue.main.async {
            UIApplication.shared.isIdleTimerDisabled = false
            Self.vibrate(times: 2)
        }
        notifyListeners("state", data: ["recording": false, "reason": reason])
    }

    private func startSegment() {
        let name = "werwolf-\(Int(Date().timeIntervalSince1970)).mov"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
        output.startRecording(to: url, recordingDelegate: self)
    }

    private func startTimer() {
        segmentTimer?.cancel()
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + segmentSeconds, repeating: segmentSeconds)
        timer.setEventHandler { [weak self] in
            guard let self = self, self.wantRecording, self.output.isRecording else { return }
            // Teil-Datei beenden; der Delegate startet sofort die nächste
            self.output.stopRecording()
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
        var usable = error == nil
        if let error = error as NSError?,
           let done = error.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool {
            usable = done
        }
        if usable || FileManager.default.fileExists(atPath: outputFileURL.path) {
            save(outputFileURL)
        }
        queue.async {
            if self.wantRecording {
                self.startSegment()
            } else if self.session.isRunning {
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

    // MARK: Kamera einrichten

    private func configure(camera: String, presetId: String) throws {
        guard let device = Self.device(camera) else { throw RecorderError("Keine Kamera gefunden") }
        let preset = presets.first { $0.id == presetId } ?? presets[2]
        guard let format = Self.format(device, preset) else {
            throw RecorderError("\(preset.id) wird von dieser Kamera nicht unterstützt")
        }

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

        try device.lockForConfiguration()
        device.activeFormat = format
        let duration = CMTime(value: 1, timescale: CMTimeScale(preset.fps))
        device.activeVideoMinFrameDuration = duration
        device.activeVideoMaxFrameDuration = duration
        device.unlockForConfiguration()

        if let conn = output.connection(with: .video) {
            if output.availableVideoCodecTypes.contains(.hevc) {
                output.setOutputSettings([AVVideoCodecKey: AVVideoCodecType.hevc], for: conn)
            }
            if #available(iOS 17.0, *) {
                if conn.isVideoRotationAngleSupported(90) { conn.videoRotationAngle = 90 }
            } else if conn.isVideoOrientationSupported {
                conn.videoOrientation = .portrait
            }
            if conn.isVideoStabilizationSupported {
                conn.preferredVideoStabilizationMode = .standard
            }
        }
    }

    private static func device(_ camera: String) -> AVCaptureDevice? {
        AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: camera == "front" ? .front : .back)
    }

    private static func format(_ device: AVCaptureDevice, _ preset: VideoPreset) -> AVCaptureDevice.Format? {
        let matching = device.formats.filter { f in
            let dim = CMVideoFormatDescriptionGetDimensions(f.formatDescription)
            return dim.width == preset.width && dim.height == preset.height
                && f.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= preset.fps }
        }
        // Bevorzugt das Video-Bereichs-Format (420v/420f) gegenüber exotischen Formaten
        return matching.first {
            let sub = CMFormatDescriptionGetMediaSubType($0.formatDescription)
            return sub == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange || sub == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange
        } ?? matching.first
    }

    private static func requestAccess() async -> Bool {
        let video = await AVCaptureDevice.requestAccess(for: .video)
        let audio = await AVCaptureDevice.requestAccess(for: .audio)
        let photos = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return video && audio && (photos == .authorized || photos == .limited)
    }

    private static func vibrate(times: Int) {
        let gen = UIImpactFeedbackGenerator(style: .heavy)
        gen.prepare()
        for i in 0..<times {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(i) * 0.18) { gen.impactOccurred() }
        }
    }
}

private struct RecorderError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

@preconcurrency import AVFoundation
import Photos
import UIKit

// Videoformate, Kameras und Vibrationen

struct VideoPreset: Sendable, Identifiable {
    let id: String
    let label: String
    let width: Int32
    let height: Int32
    let fps: Double
}

let videoPresets: [VideoPreset] = [
    VideoPreset(id: "1080p30", label: "1080p · 30", width: 1920, height: 1080, fps: 30),
    VideoPreset(id: "1080p60", label: "1080p · 60", width: 1920, height: 1080, fps: 60),
    VideoPreset(id: "4k30", label: "4K · 30", width: 3840, height: 2160, fps: 30),
    VideoPreset(id: "4k60", label: "4K · 60", width: 3840, height: 2160, fps: 60),
    VideoPreset(id: "4k120", label: "4K · 120", width: 3840, height: 2160, fps: 120),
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
        if conn.isVideoRotationAngleSupported(90) { conn.videoRotationAngle = 90 }
    }

    static var cameraAllowed: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    static var photosAllowed: Bool {
        [.authorized, .limited].contains(PHPhotoLibrary.authorizationStatus(for: .addOnly))
    }

    /// Schon einmal abgelehnt? Dann fragt iOS nicht mehr nach.
    static var accessDenied: Bool {
        [AVMediaType.video, .audio].contains { [.denied, .restricted].contains(AVCaptureDevice.authorizationStatus(for: $0)) }
            || [.denied, .restricted].contains(PHPhotoLibrary.authorizationStatus(for: .addOnly))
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
    @MainActor static func tap(times: Int) {
        pulse(UIImpactFeedbackGenerator(style: .light), times: times, gap: .milliseconds(120))
    }

    @MainActor static func vibrate(times: Int) {
        pulse(UIImpactFeedbackGenerator(style: .heavy), times: times, gap: .milliseconds(180))
    }

    @MainActor private static func pulse(_ generator: UIImpactFeedbackGenerator, times: Int, gap: Duration) {
        generator.prepare()
        Task {
            for i in 0..<times {
                if i > 0 { try? await Task.sleep(for: gap) }
                generator.impactOccurred(intensity: 1)
            }
        }
    }
}

struct RecorderError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

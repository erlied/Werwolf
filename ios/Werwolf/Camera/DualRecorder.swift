@preconcurrency import AVFoundation

// Beide Kameras gleichzeitig (zwei getrennte Videos)

/// Schreibt eine Teil-Datei für eine Kamera (Video + Ton).
/// Wird nur auf `dataQueue` benutzt.
final class SegmentWriter: @unchecked Sendable {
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

    /// z. B. weil der Speicher voll ist
    var failed: Bool { writer.status == .failed }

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

    func finish(_ done: @escaping @Sendable (URL?) -> Void) {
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

final class DualRecorder: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate,
    @unchecked Sendable
{
    private let session = AVCaptureMultiCamSession()
    private let backOut = AVCaptureVideoDataOutput()
    private let frontOut = AVCaptureVideoDataOutput()
    private let audioOut = AVCaptureAudioDataOutput()
    private let dataQueue = DispatchQueue(label: "werwolf.dual.data")
    private var writers: [String: SegmentWriter] = [:]
    private var recording = false
    private let onFile: @Sendable (URL) -> Void
    private let onFailure: @Sendable () -> Void

    init(
        preset: VideoPreset, onFile: @escaping @Sendable (URL) -> Void, onFailure: @escaping @Sendable () -> Void
    ) throws {
        self.onFile = onFile
        self.onFailure = onFailure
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
        let audioSettings = audioOut.recommendedAudioSettingsForAssetWriter(writingTo: .mov)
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
        if writers.isEmpty || writers.values.contains(where: \.failed) {
            recording = false
            onFailure()
        }
    }
}

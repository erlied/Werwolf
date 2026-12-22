import AVFoundation
import Foundation
import Photos
import UIKit

/// Bringt fertige Videos in die Fotos-App. Eine Datei wird erst gelöscht, wenn sie dort angekommen ist;
/// bis dahin liegt sie in einem eigenen Ordner, und jeder Start der App versucht es noch einmal.
actor VideoStore {
    static let shared = VideoStore()

    private let folder = URL.applicationSupportDirectory.appending(path: "Aufnahmen")
    /// Dateien, die gerade übertragen werden
    private var busy: Set<String> = []

    /// Videos, die noch nicht in Fotos sind (ohne laufende Übertragungen)
    var waiting: Int { files.count { !busy.contains($0.lastPathComponent) } }

    private var files: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    /// false = noch nicht in Fotos, Datei bleibt erhalten
    func save(_ url: URL) async -> Bool {
        // Hält die App am Leben, falls sie gerade verlassen wird
        let background = await BackgroundTime("werwolf-save")
        let ok = await transfer(keep(url))
        await background.end()
        return ok
    }

    /// Liegen gebliebene Videos nachholen, ohne nach einer Erlaubnis zu fragen
    func retry() async {
        guard !files.isEmpty, CameraTools.photosAllowed else { return }
        for url in files where !busy.contains(url.lastPathComponent) { _ = await transfer(url) }
    }

    /// Aus dem temporären Ordner holen, den iOS jederzeit leeren darf
    private func keep(_ url: URL) -> URL {
        var folder = folder
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        let kept = folder.appending(path: url.lastPathComponent)
        do {
            try FileManager.default.moveItem(at: url, to: kept)
            return kept
        } catch {
            return url
        }
    }

    private func transfer(_ url: URL) async -> Bool {
        busy.insert(url.lastPathComponent)
        defer { busy.remove(url.lastPathComponent) }
        do {
            try await Self.addToPhotos(url)
            try? FileManager.default.removeItem(at: url)
            return true
        } catch {
            // Nur eine nachweislich kaputte Datei löschen: Sie ließe sich nie übernehmen
            if let playable = try? await AVURLAsset(url: url).load(.isPlayable), !playable {
                try? FileManager.default.removeItem(at: url)
            }
            return false
        }
    }

    private nonisolated static func addToPhotos(_ url: URL) async throws {
        try await PHPhotoLibrary.shared().performChanges {
            PHAssetCreationRequest.creationRequestForAssetFromVideo(atFileURL: url)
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

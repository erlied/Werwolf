import Dispatch
import Foundation

// Speicherung als JSON-Dateien. Spielerliste und Spielstand liegen GETRENNT,
// damit die Namen erhalten bleiben, egal was mit einer Runde passiert.

public struct Session: Codable, Sendable, Equatable {
    public enum Screen: String, Codable, Sendable {
        case deal, ready, game
    }

    public var store: GameStore
    public var screen: Screen
    public var dealIndex: Int

    public init(store: GameStore, screen: Screen = .deal, dealIndex: Int = 0) {
        self.store = store
        self.screen = screen
        self.dealIndex = dealIndex
    }
}

/// Liest beim Start, schreibt danach im Hintergrund und immer der Reihe nach.
public final class Storage: Sendable {
    /// So viele Rückgängig-Schritte überleben einen Neustart
    static let savedUndo = 60

    private let rosterFile: URL
    private let sessionFile: URL
    private let queue = DispatchQueue(label: "werwolf.storage", qos: .userInitiated)

    public init(directory: URL) {
        rosterFile = directory.appending(path: "roster.json")
        sessionFile = directory.appending(path: "session.json")
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Schon einmal gespeichert? Sonst werden die Daten der früheren Web-Fassung übernommen.
    public var isEmpty: Bool {
        !FileManager.default.fileExists(atPath: rosterFile.path)
    }

    public func loadRoster() -> Roster {
        (try? Data(contentsOf: rosterFile)).flatMap(Self.decodeRoster) ?? Roster()
    }

    public func loadSession() -> Session? {
        (try? Data(contentsOf: sessionFile)).flatMap(Self.decodeSession)
    }

    public func save(_ roster: Roster) {
        write(roster, to: rosterFile)
    }

    /// nil löscht den Spielstand
    public func save(_ session: Session?) {
        guard var session else {
            queue.async { [sessionFile] in try? FileManager.default.removeItem(at: sessionFile) }
            return
        }
        session.store = session.store.trimmed(to: Self.savedUndo)
        write(session, to: sessionFile)
    }

    /// Wartet, bis alles geschrieben ist (bevor die App in den Hintergrund geht)
    public func flush() {
        queue.sync {}
    }

    /// Daten der früheren Web-Fassung (gleiches JSON-Format)
    public static func decodeRoster(_ data: Data) -> Roster? {
        try? JSONDecoder().decode(Roster.self, from: data)
    }

    public static func decodeSession(_ data: Data) -> Session? {
        guard let session = try? JSONDecoder().decode(Session.self, from: data),
            session.store.state.version == 1
        else { return nil }
        return session
    }

    private func write(_ value: some Encodable & Sendable, to file: URL) {
        queue.async {
            guard let data = try? JSONEncoder().encode(value) else { return }
            try? data.write(to: file, options: .atomic)
        }
    }
}

import Foundation
import Observation

/// Zustand der ganzen App: Spielerliste, laufende Runde und welcher Bildschirm zu sehen ist.
@MainActor
@Observable
public final class AppModel {
    public enum Screen: Sendable, Equatable {
        case start, setup, settings, deal, ready, game, end
    }

    public enum Menu: Sendable {
        case start, setup, settings
    }

    /// Richtung der letzten Navigation: vorwärts (von rechts) oder zurück (von links)
    public enum Direction: Sendable {
        case none, forward, back
    }

    public var roster: Roster {
        didSet { rosterChanged(from: oldValue) }
    }

    public private(set) var menu = Menu.start
    public private(set) var direction = Direction.none {
        didSet { navigations += 1 }
    }
    public private(set) var session: Session? {
        didSet { if let session { storage.save(session) } }
    }

    /// Zählt Spielschritte, damit jeder neu einblendet; `steppedBack`: der letzte war ein Zurücknehmen
    public private(set) var revision = 0
    public private(set) var steppedBack = false
    /// Zählt Wechsel zwischen Bildschirmen
    public private(set) var navigations = 0

    /// Runde vom letzten Mal, die sich fortsetzen lässt
    public private(set) var saved: Session?

    @ObservationIgnored private let storage: Storage
    @ObservationIgnored private var adopting = false

    public init(storage: Storage) {
        self.storage = storage
        roster = storage.loadRoster()
        saved = storage.loadSession()
        if saved?.store.state.phase == .over { discardSaved() }
    }

    public var screen: Screen {
        if let session {
            return switch session.screen {
            case .deal: .deal
            case .ready: .ready
            case .game: session.store.state.phase == .over ? .end : .game
            }
        }
        return switch menu {
        case .start: .start
        case .setup: .setup
        case .settings: .settings
        }
    }

    // MARK: Spielerliste

    private func rosterChanged(from old: Roster) {
        guard roster != old else { return }
        // Rollen automatisch an die Zahl der Mitspieler anpassen
        if !adopting, roster.activePlayers.count != old.activePlayers.count {
            var next = roster
            next.refitRoles()
            if next != roster {
                roster = next
                storage.save(next)
                return
            }
        }
        storage.save(roster)
    }

    /// Einmalige Übernahme aus der früheren Web-Fassung
    public func adopt(roster: Roster?, session: Session?) {
        // Die Rollen sind schon von Hand eingestellt und bleiben genau so
        adopting = true
        if let roster { self.roster = roster }
        adopting = false
        storage.save(self.roster)
        if let session, self.session == nil, session.store.state.phase != .over {
            saved = session
            storage.save(session)
        }
    }

    // MARK: Navigation

    public func show(_ menu: Menu) {
        direction = menu == .start ? .back : .forward
        self.menu = menu
    }

    public func startGame() {
        guard roster.validate().ok else { return }
        let players = roster.activePlayers.map {
            (id: $0.id, name: $0.name.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let deck = roster.orderedDeck(usePreset: roster.preset.active)
        guard let state = try? GameState.newGame(players: players, deck: deck, settings: roster.settings) else { return }
        direction = .forward
        // Voreinstellung gilt nur für eine Runde
        roster.preset.active = false
        saved = nil
        session = Session(store: GameStore(state))
    }

    public func resume() {
        guard let saved else { return }
        direction = .forward
        session = saved
        self.saved = nil
    }

    public func discardSaved() {
        saved = nil
        storage.save(nil as Session?)
    }

    public func endSession(to menu: Menu) {
        direction = .back
        session = nil
        self.menu = menu
        discardSaved()
    }

    // MARK: Verteilen

    public func setDealIndex(_ index: Int) {
        session?.dealIndex = index
    }

    public func finishDealing() {
        direction = .forward
        session?.screen = .ready
    }

    public func backToDealing() {
        direction = .back
        session?.screen = .deal
    }

    public func beginNight() {
        direction = .forward
        session?.screen = .game
    }

    // MARK: Spiel

    /// Spielschritt ausführen. false = ungültig, nichts geändert.
    @discardableResult
    public func perform(_ action: (GameState) -> GameState?) -> Bool {
        guard var next = session, next.store.apply(action) else { return false }
        commit(next, back: false)
        return true
    }

    public func undo() {
        guard var next = session, next.store.undo() else { return }
        commit(next, back: true)
    }

    private func commit(_ next: Session, back: Bool) {
        let before = screen
        session = next
        revision += 1
        steppedBack = back
        // Spielende und zurück: überblenden, nicht seitlich gleiten
        if screen != before { direction = .none }
    }

    /// Vor dem Wechsel in den Hintergrund: alles sicher schreiben
    public func flush() {
        storage.flush()
    }
}

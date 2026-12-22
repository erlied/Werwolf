// Eingriffe des Erzählers. Wie überall: neuer Zustand oder nil, wenn sich nichts ändert.

public extension GameState {
    /// Spieler verlässt die Runde: weg OHNE Rolleneffekte.
    func removingPlayer(_ id: String) -> GameState? {
        guard let i = players.firstIndex(where: { $0.id == id }), !players[i].removed else { return nil }
        var s = self
        let wasAlive = players[i].alive
        s.players[i].removed = true
        s.players[i].alive = false
        s.log.append("\(players[i].name) hat die Runde verlassen.")
        if lovers?.contains(id) == true { s.lovers = nil }
        if nightData.wolfTarget == id { s.nightData.wolfTarget = nil }
        if nightData.protected == id { s.nightData.protected = nil }
        if nightData.infected == id { s.nightData.infected = nil }
        if nightData.poisoned == id { s.nightData.poisoned = nil }
        if nightData.whiteTarget == id { s.nightData.whiteTarget = nil }
        if guardLast == id { s.guardLast = nil }
        if tetanus?.id == id { s.tetanus = nil }
        // offene Folgeschritte dieses Spielers verwerfen
        func drop(_ steps: inout [Step]) {
            steps.removeAll { $0.kind == .hunter && $0.pid == id }
            for i in steps.indices where steps[i].followups != nil { drop(&steps[i].followups!) }
        }
        drop(&s.queue)
        if s.current.followups != nil { drop(&s.current.followups!) }
        if phase == .over { return s }

        if !s.isUndecided, let w = s.checkWinner() {
            s.endGame(w)
            return s
        }
        if captain == id {
            s.captain = nil
            if wasAlive {
                s.queue.insert(s.current, at: 0)
                s.current = Step(.successor, pid: id)
                return s
            }
        }
        if s.current.kind == .hunter && s.current.pid == id {
            s.advance()
            return s
        }
        s.revalidateCurrent()
        return s
    }

    /// Spieler manuell töten (mit Rolleneffekten: Liebespaar, Jäger, Hauptmann).
    func killingPlayer(_ id: String) -> GameState? {
        guard player(id)?.alive == true, phase != .over else { return nil }
        var s = self
        var deaths: [Death] = []
        let follow = s.kill(id, .admin, &deaths)
        if !follow.isEmpty || deaths.count > 1 {
            let text = deaths.map(s.deathSentence).joined(separator: "\n")
            s.queue.insert(contentsOf: [s.announce(text, deaths, follow), s.current], at: 0)
            s.advance()
            return s
        }
        if !s.isUndecided, let w = s.checkWinner() {
            s.endGame(w)
            return s
        }
        s.revalidateCurrent()
        return s
    }

    func revivingPlayer(_ id: String) -> GameState? {
        guard let i = players.firstIndex(where: { $0.id == id }), !players[i].alive, !players[i].removed else { return nil }
        var s = self
        s.players[i].alive = true
        s.players[i].deathCause = nil
        s.log.append("\(players[i].name) wurde vom Erzähler wiederbelebt.")
        if phase == .over {
            if let w = s.checkWinner() {
                s.winner = w
                return s
            }
            s.winner = nil
            s.nightData = NightData()
            if night > day { s.startDay() } else { s.startNight() }
        }
        return s
    }

    func changingRole(_ id: String, to role: RoleId) -> GameState? {
        guard let i = players.firstIndex(where: { $0.id == id }) else { return nil }
        var s = self
        s.log.append("Rolle von \(players[i].name): \(players[i].role.def.name) → \(role.def.name)")
        s.players[i].role = role
        if phase != .over, !s.isUndecided, let w = s.checkWinner() { s.endGame(w) }
        return s
    }

    /// Aktuellen Schritt überspringen, ohne Wirkung
    func skippingStep() -> GameState? {
        guard phase != .over else { return nil }
        var s = self
        s.sleepText = ""
        if current.kind == .dawn || current.kind == .announce {
            s.queue.insert(contentsOf: current.followups ?? [], at: 0)
        }
        s.finishStep()
        return s
    }

    /// Phase manuell wechseln
    func switchingPhase(toNight: Bool) -> GameState? {
        var s = self
        s.winner = nil
        s.sleepText = ""
        if toNight {
            s.startNight()
        } else {
            // Nacht-Daten nur auswerten, wenn wir gerade in einer Nacht sind
            if phase != .night { s.nightData = NightData() }
            s.startDay()
        }
        return s
    }
}

private extension GameState {
    /// Der laufende Schritt oder einer danach kann den Ausgang noch ändern: Dann wird der Sieg erst später geprüft.
    var isUndecided: Bool {
        winnerIsBlocked || [.hunter, .thief].contains(current.kind)
            || (current.followups ?? []).contains { $0.kind == .hunter }
    }

    mutating func revalidateCurrent() {
        if phase == .over { return }
        switch current.kind {
        case .hunter, .successor:
            let p = player(current.pid)
            if p == nil || (current.kind == .hunter && p?.removed == true) || !isApplicable(current) { advance() }
        case .seerResult, .foxResult, .dawn, .announce, .nightStart, .gameOver:
            break
        default:
            if !isApplicable(current) { advance() }
        }
    }
}

// MARK: - Rückgängig

public struct GameStore: Codable, Sendable, Equatable {
    public private(set) var state: GameState
    public private(set) var past: [GameState]

    public static let maxUndo = 150

    public init(_ state: GameState, past: [GameState] = []) {
        self.state = state
        self.past = past
    }

    /// Aktion ausführen. false = nichts geändert, kein neuer Rückgängig-Schritt.
    @discardableResult
    public mutating func apply(_ action: (GameState) -> GameState?) -> Bool {
        guard let next = action(state) else { return false }
        past.append(state)
        if past.count > Self.maxUndo { past.removeFirst(past.count - Self.maxUndo) }
        state = next
        return true
    }

    @discardableResult
    public mutating func undo() -> Bool {
        guard let last = past.popLast() else { return false }
        state = last
        return true
    }

    /// Für das Speichern: nur die letzten Schritte behalten
    public func trimmed(to count: Int) -> GameStore {
        GameStore(state, past: past.suffix(count))
    }
}

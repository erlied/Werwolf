// Reine Spiellogik als Zustandsmaschine. Kein UI-Code.
//
// Jede öffentliche Aktion nimmt den Zustand und gibt einen NEUEN zurück – oder nil, wenn die
// Eingabe ungültig ist und sich nichts ändert (dann entsteht auch kein Schritt zum Zurücknehmen).

public enum Input: Sendable, Equatable {
    case next
    case players([String])
    case option(String)
}

public enum GameError: Error, Equatable {
    case zuWenigeSpieler
    case kartenanzahl(ist: Int, soll: Int)
}

public func requiredCards(playerCount: Int, deck: [RoleId]) -> Int {
    deck.contains(.dieb) ? playerCount + 2 : playerCount
}

/// Fisher-Yates; `rng` liefert Werte in 0..<1
public func shuffled<T>(_ items: [T], rng: () -> Double = { .random(in: 0..<1) }) -> [T] {
    var a = items
    for i in stride(from: a.count - 1, to: 0, by: -1) {
        a.swapAt(i, Int(rng() * Double(i + 1)))
    }
    return a
}

// MARK: - Spielstart

public extension GameState {
    /// `deck`: Karte i geht an Spieler i, der Rest (bei Dieb: 2 Karten) liegt in der Mitte.
    static func newGame(
        players: [(id: String, name: String)], deck: [RoleId], settings: Settings = Settings()
    ) throws -> GameState {
        guard players.count >= 2 else { throw GameError.zuWenigeSpieler }
        let need = requiredCards(playerCount: players.count, deck: deck)
        guard deck.count == need else { throw GameError.kartenanzahl(ist: deck.count, soll: need) }
        var s = GameState(
            players: zip(players, deck).map { Player(id: $0.id, name: $0.name, role: $1, startRole: $1) },
            settings: settings,
            extraCards: Array(deck.dropFirst(players.count))
        )
        s.startNight()
        return s
    }
}

// MARK: - Phasen

private let nightSteps: [RoleId: [StepKind]] = [
    .dieb: [.thief],
    .amor: [.cupid, .lovers],
    .wildeskind: [.wildchild],
    .seherin: [.seer],
    .fuchs: [.fox],
    .heiler: [.guardian],
    .werwolf: [.wolves],
    .urwolf: [.urwolf],
    .weisserwolf: [.whitewolf],
    .hexe: [.witchHeal, .witchPoison],
]

extension GameState {
    mutating func startNight() {
        phase = .night
        night += 1
        nightData = NightData()
        phaseDone = 0
        sleepText = ""
        var present = Set(inGame.map(\.role))
        if night == 1 { present.formUnion(extraCards) }
        // Die Werwölfe erwachen immer (auch wenn nur infizierte oder das wilde Kind übrig sind)
        present.insert(.werwolf)
        var steps: [Step] = []
        let defs = RoleDef.all
            .compactMap { def in def.night.map { (def.id, $0) } }
            .filter { present.contains($0.0) }
            .sorted { $0.1.order < $1.1.order }
        for (id, def) in defs {
            if def.when == .first && night != 1 { continue }
            if def.when == .even && night % 2 != 0 { continue }
            if let kinds = nightSteps[id] {
                steps += kinds.map { Step($0) }
            } else {
                steps.append(Step(.generic, role: id))
            }
        }
        current = Step(.nightStart)
        queue = steps
        log.append("— Nacht \(night) —")
    }

    mutating func startDay() {
        phase = .day
        day = night
        phaseDone = 0
        var steps = [Step(.bear)]
        if settings.captainElection && day == 1 && captain == nil {
            steps.append(Step(.captainElection))
        }
        steps.append(Step(.vote))
        queue = steps
        log.append("— Tag \(day) —")
        current = resolveDawn()
    }
}

// MARK: - Tod

extension GameState {
    /// Tötet einen Spieler mit allen Rolleneffekten. Gibt Folgeschritte zurück.
    mutating func kill(_ id: String, _ cause: DeathCause, _ deaths: inout [Death]) -> [Step] {
        guard let index = players.firstIndex(where: { $0.id == id }), players[index].alive, !players[index].removed
        else { return [] }
        players[index].alive = false
        players[index].deathCause = cause
        let p = players[index]
        deaths.append(Death(id: id, cause: cause))
        log.append("\(p.name) (\(p.role.def.name)) – \(cause.label)")
        var follow: [Step] = []

        // Die Alte: getötet vom Dorf, Jäger oder Hexe → Dorf verliert Fähigkeiten
        if p.role == .alte && [.vote, .hunter, .poison].contains(cause) && !powersLost {
            powersLost = true
            log.append("Die Alte wurde getötet – alle Dorfbewohner verlieren ihre Fähigkeiten.")
        }
        // Wildes Kind: Vorbild stirbt → wird Werwolf
        if wildChildModel == id && !wildChildTurned, let child = aliveWithRole(.wildeskind) {
            wildChildTurned = true
            log.append("\(child.name) (Wildes Kind) wird zum Werwolf.")
        }
        // Jäger schießt – laut Anleitung nur, wenn ihn die Werwölfe oder das Dorf töten
        let hunterShoots = settings.hunterAlways || [.wolves, .vote, .admin].contains(cause)
        if p.role == .jaeger && hasPower(p) && hunterShoots {
            follow.append(Step(.hunter, pid: id))
        }
        // Hauptmann bestimmt Nachfolger
        if captain == id {
            follow.append(Step(.successor, pid: id))
        }
        // Liebespaar stirbt mit
        if let lovers, lovers.contains(id) {
            let other = lovers[0] == id ? lovers[1] : lovers[0]
            follow += kill(other, .grief, &deaths)
        }
        return follow
    }

    func deathSentence(_ d: Death) -> String {
        guard let p = player(d.id) else { return "" }
        let who = p.name + (settings.revealRoles ? " (\(p.role.label))" : "")
        switch d.cause {
        case .grief: return "\(who) ist aus Liebeskummer gestorben."
        case .hunter: return "\(who) wurde vom Jäger erschossen."
        case .vote: return "\(who) wurde vom Dorf hingerichtet."
        case .admin: return "\(who) ist gestorben."
        default: return "\(who) ist in dieser Nacht gestorben."
        }
    }

    func causeHint(_ deaths: [Death]) -> String {
        deaths.map { "\(nameOf($0.id)): \($0.cause.label)" }.joined(separator: "\n")
    }

    mutating func resolveDawn() -> Step {
        var deaths: [Death] = []
        var follow: [Step] = []
        let n = nightData
        var hints: [String] = []

        // Ritter: Tetanus aus der Vornacht
        if let t = tetanus, t.night < night {
            follow += kill(t.id, .ritter, &deaths)
            tetanus = nil
        }

        let victim = wolfVictim
        if let target = n.wolfTarget, victim == nil {
            if n.protected == target { hints.append("\(nameOf(target)) wurde vom Heiler beschützt.") }
            if n.infected == target { hints.append("\(nameOf(target)) wurde infiziert.") }
        }
        if let victim, n.healed {
            hints.append("\(nameOf(victim)) wurde von der Hexe gerettet.")
        } else if let victim, let p = player(victim) {
            if p.role == .alte && !(alteHits ?? []).contains(p.id) && hasPower(p) {
                alteHit = true
                alteHits = (alteHits ?? []) + [p.id]
                hints.append("\(p.name) (Die Alte) hat den Angriff überlebt.")
            } else {
                follow += kill(victim, .wolves, &deaths)
                if p.role == .ritter, let killed = player(victim), hasPower(killed) {
                    infectWithTetanus(from: p, &hints)
                }
            }
        }
        if let target = n.whiteTarget { follow += kill(target, .whitewolf, &deaths) }
        if let target = n.poisoned { follow += kill(target, .poison, &deaths) }

        var lines = ["Es wird Tag. Das Dorf erwacht – alle öffnen die Augen."]
        if deaths.isEmpty {
            lines.append("In dieser Nacht ist niemand gestorben.")
        } else {
            lines += deaths.map(deathSentence)
        }
        return Step(
            .dawn, text: lines.joined(separator: "\n"), hint: joinLines([causeHint(deaths)] + hints),
            followups: follow, deaths: deaths
        )
    }

    /// Der erste lebende Werwolf links vom Ritter verletzt sich am rostigen Schwert.
    private mutating func infectWithTetanus(from knight: Player, _ hints: inout [String]) {
        let all = inGame
        guard let idx = all.firstIndex(where: { $0.id == knight.id }) else { return }
        for i in 1..<max(all.count, 1) {
            let q = all[(idx + i) % all.count]
            if q.alive && isWerewolf(q) {
                tetanus = Tetanus(id: q.id, night: night)
                hints.append("\(q.name) hat sich am rostigen Schwert verletzt und stirbt in der nächsten Nacht.")
                return
            }
        }
    }
}

// MARK: - Ablauf

extension GameState {
    func isApplicable(_ step: Step) -> Bool {
        let alive = alivePlayers
        switch step.kind {
        case .thief: return aliveWithRole(.dieb) != nil && extraCards.count == 2
        case .cupid: return aliveWithRole(.amor) != nil
        case .lovers: return lovers != nil
        case .wildchild: return aliveWithRole(.wildeskind) != nil && wildChildModel == nil
        case .seer: return !powered(.seherin).isEmpty
        case .fox: return !powered(.fuchs).isEmpty && foxActive
        case .guardian: return !powered(.heiler).isEmpty
        case .wolves: return alive.contains(where: isWerewolf)
        case .urwolf:
            guard let target = nightData.wolfTarget else { return false }
            return aliveWithRole(.urwolf) != nil && !urwolfUsed && nightData.protected != target
                && player(target)?.alive == true
        case .whitewolf:
            guard let p = aliveWithRole(.weisserwolf) else { return false }
            return alive.contains { $0.id != p.id && isWerewolf($0) }
        case .witchHeal, .witchPoison: return !powered(.hexe).isEmpty && (potions.heal || potions.poison)
        case .generic: return step.role.map { aliveWithRole($0) != nil } ?? false
        case .bear: return !powered(.baerenfuehrer).isEmpty
        case .captainElection: return captain == nil && alive.count > 1
        case .hunter, .successor: return alive.contains { $0.id != step.pid }
        case .nightStart, .seerResult, .foxResult, .dawn, .vote, .announce, .gameOver: return true
        }
    }

    /// Solange einer dieser Schritte aussteht, wird der Sieg noch nicht geprüft
    /// (der Jäger kann noch schießen, der Dieb kann noch zum Werwolf werden).
    var winnerIsBlocked: Bool {
        queue.contains { [.announce, .hunter, .thief].contains($0.kind) }
    }

    /// Nächsten Schritt aktivieren (prüft vorher den Sieg)
    mutating func advance() {
        while true {
            if !winnerIsBlocked, let w = checkWinner() {
                endGame(w)
                return
            }
            if queue.isEmpty {
                if phase == .night { startDay() } else { startNight() }
                return
            }
            let next = queue.removeFirst()
            if isApplicable(next) {
                current = activate(next)
                return
            }
        }
    }

    func activate(_ step: Step) -> Step {
        guard step.kind == .bear else { return step }
        var lines: [String] = []
        var growl = false
        for bear in powered(.baerenfuehrer) {
            let n = neighbors(bear.id)
            let sides = [n.left, n.right].compactMap { $0 }
            let growls = sides.contains(where: isWerewolf)
            growl = growl || growls
            lines.append(
                "Nachbarn von \(bear.name): \(sides.map(\.name).joined(separator: " und "))\(growls ? " → brummt" : "")"
            )
        }
        var s = step
        s.result = growl
        s.text = growl ? "Der Bär brummt: „Grrrrr!“" : "Der Bär bleibt heute Morgen still."
        s.hint = lines.joined(separator: "\n")
        return s
    }

    mutating func endGame(_ w: Winner) {
        phase = .over
        winner = w
        queue = []
        current = Step(.gameOver)
        log.append(w.label)
    }

    mutating func finishStep(_ followups: [Step] = []) {
        phaseDone += 1
        queue.insert(contentsOf: followups, at: 0)
        advance()
    }

    func announce(_ text: String, _ deaths: [Death] = [], _ followups: [Step] = []) -> Step {
        Step(
            .announce, text: text, hint: deaths.isEmpty ? nil : causeHint(deaths),
            followups: followups, deaths: deaths
        )
    }
}

// MARK: - Eingabe anwenden

public extension GameState {
    /// Eingabe zum aktuellen Schritt. nil = passt nicht, nichts ändert sich.
    func submit(_ input: Input) -> GameState? {
        var s = self
        return s.handle(input) ? s : nil
    }
}

private extension GameState {
    mutating func sleep(_ role: RoleId) {
        sleepText = role.def.night?.sleep ?? ""
    }

    mutating func handle(_ input: Input) -> Bool {
        let step = current
        var ids: [String] = []
        var option = ""
        switch input {
        case .next: break
        case .players(let list): ids = list
        case .option(let id): option = id
        }
        if step.kind != .urwolf { sleepText = "" }

        switch step.kind {
        case .gameOver:
            return false

        case .thief:
            guard let thief = players.firstIndex(where: { $0.role == .dieb && $0.alive && !$0.removed }) else { return false }
            let bothWolves = extraCards.allSatisfy { $0.def.team == .werwolf }
            let card = option == "card0" ? 0 : option == "card1" ? 1 : nil
            if card == nil && bothWolves { return false } // muss einen Werwolf nehmen
            if let card, extraCards.indices.contains(card) {
                let taken = extraCards[card]
                extraCards[card] = .dieb
                players[thief].role = taken
                log.append("\(players[thief].name) (Dieb) nimmt die Karte \(taken.def.name).")
            } else {
                players[thief].role = .dorfbewohner
                log.append("\(players[thief].name) (Dieb) behält keine Karte und wird Dorfbewohner.")
            }
            sleep(.dieb)

        case .cupid:
            guard ids.count == 2 else { return false }
            lovers = ids
            log.append("Liebespaar: \(nameOf(ids[0])) und \(nameOf(ids[1]))")
            sleep(.amor)

        case .lovers, .nightStart, .bear:
            break

        case .wildchild:
            guard ids.count == 1 else { return false }
            wildChildModel = ids[0]
            log.append("Vorbild des wilden Kindes: \(nameOf(ids[0]))")
            sleep(.wildeskind)

        case .seer:
            guard ids.count == 1 else { return false }
            log.append("Seherin sieht \(nameOf(ids[0])).")
            phaseDone += 1
            current = Step(.seerResult, pid: ids[0])
            return true

        case .seerResult:
            sleep(.seherin)

        case .fox:
            guard ids.count == min(3, alivePlayers.count) else { return false }
            let found = ids.contains { id in player(id).map(isWerewolf) ?? false }
            if !found { foxActive = false }
            log.append(
                "Fuchs schnüffelt bei \(joinNames(ids.map(nameOf))): \(found ? "Werwolf dabei" : "kein Werwolf – verliert die Gabe")."
            )
            phaseDone += 1
            current = Step(.foxResult, pid: ids.first, result: found)
            return true

        case .foxResult:
            sleep(.fuchs)

        case .guardian:
            guard ids.count == 1 else { return false }
            nightData.protected = ids[0]
            guardLast = ids[0]
            log.append("Heiler schützt \(nameOf(ids[0])).")
            sleep(.heiler)

        case .wolves:
            guard ids.count == 1 else { return false }
            nightData.wolfTarget = ids[0]
            log.append("Werwölfe wählen \(nameOf(ids[0])).")
            sleep(.werwolf)

        case .urwolf:
            if option == "infect", let t = players.firstIndex(where: { $0.id == nightData.wolfTarget }) {
                players[t].infected = true
                urwolfUsed = true
                nightData.infected = players[t].id
                log.append("Urwolf infiziert \(players[t].name).")
            }
            // sleepText der Werwölfe bleibt stehen

        case .whitewolf:
            guard ids.count <= 1 else { return false }
            nightData.whiteTarget = ids.first
            if let id = ids.first { log.append("Weißer Werwolf tötet \(nameOf(id)).") }
            sleep(.weisserwolf)

        case .witchHeal:
            if option == "heal", potions.heal, let victim = wolfVictim {
                potions.heal = false
                nightData.healed = true
                log.append("Hexe rettet \(nameOf(victim)).")
            }
            if !potions.poison { sleep(.hexe) }

        case .witchPoison:
            guard ids.count <= 1 else { return false }
            if let id = ids.first, potions.poison {
                potions.poison = false
                nightData.poisoned = id
                log.append("Hexe vergiftet \(nameOf(id)).")
            }
            sleep(.hexe)

        case .generic:
            if let role = step.role { sleep(role) }

        case .dawn, .announce:
            finishStep(step.followups ?? [])
            return true

        case .captainElection:
            guard ids.count == 1 else { return false }
            captain = ids[0]
            log.append("\(nameOf(ids[0])) wird Hauptmann.")

        case .successor:
            guard ids.count == 1 else { return false }
            captain = ids[0]
            log.append("\(nameOf(ids[0])) ist neuer Hauptmann.")

        case .hunter:
            guard ids.count == 1 else { return false }
            var deaths: [Death] = []
            let follow = kill(ids[0], .hunter, &deaths)
            let text = (["Der Jäger \(nameOf(step.pid)) schießt."] + deaths.map(deathSentence)).joined(separator: "\n")
            phaseDone += 1
            queue.insert(announce(text, deaths, follow), at: 0)
            advance()
            return true

        case .vote:
            guard ids.count <= 1 else { return false }
            phaseDone += 1
            vote(ids.first)
            advance()
            return true
        }
        finishStep()
        return true
    }

    mutating func vote(_ id: String?) {
        guard let target = player(id) else {
            log.append("Das Dorf verurteilt niemanden.")
            queue.insert(announce("Heute wird niemand hingerichtet."), at: 0)
            return
        }
        if target.role == .dorfdepp && target.canVote && hasPower(target) {
            idiotRevealed = true
            if let i = players.firstIndex(where: { $0.id == target.id }) { players[i].canVote = false }
            log.append("\(target.name) ist der Dorfdepp und wird verschont.")
            queue.insert(
                announce(
                    "\(target.name) deckt die Karte auf: \(RoleId.dorfdepp.label)! Das Dorf verschont den Dorfdepp. Ab jetzt darf \(target.name) nicht mehr abstimmen."
                ),
                at: 0
            )
        } else {
            var deaths: [Death] = []
            let follow = kill(target.id, .vote, &deaths)
            queue.insert(announce(deaths.map(deathSentence).joined(separator: "\n"), deaths, follow), at: 0)
        }
    }
}

// Spielzustand als reine, speicherbare Daten.
// Feldnamen entsprechen dem Speicherformat der früheren Web-Fassung, damit alte Spielstände lesbar bleiben.

public struct Settings: Codable, Sendable, Equatable {
    /// Rolle der Toten beim Verkünden aufdecken
    public var revealRoles = true
    /// Hexe darf sich selbst mit dem Heiltrank retten
    public var witchSelfHeal = true
    /// Am 1. Tag wird ein Hauptmann gewählt
    public var captainElection = true
    /// Verliebte zeigen sich in der ersten Nacht gegenseitig ihre Karten (Anleitung: nein)
    public var loversShowCards = false
    /// Jäger schießt bei jedem Tod (Anleitung: nur bei Werwölfen oder Hinrichtung)
    public var hunterAlways = false

    public init(
        revealRoles: Bool = true, witchSelfHeal: Bool = true, captainElection: Bool = true,
        loversShowCards: Bool = false, hunterAlways: Bool = false
    ) {
        self.revealRoles = revealRoles
        self.witchSelfHeal = witchSelfHeal
        self.captainElection = captainElection
        self.loversShowCards = loversShowCards
        self.hunterAlways = hunterAlways
    }

    /// Fehlende Felder bekommen den Standardwert
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        revealRoles = try c.decodeIfPresent(Bool.self, forKey: .revealRoles) ?? true
        witchSelfHeal = try c.decodeIfPresent(Bool.self, forKey: .witchSelfHeal) ?? true
        captainElection = try c.decodeIfPresent(Bool.self, forKey: .captainElection) ?? true
        loversShowCards = try c.decodeIfPresent(Bool.self, forKey: .loversShowCards) ?? false
        hunterAlways = try c.decodeIfPresent(Bool.self, forKey: .hunterAlways) ?? false
    }
}

public enum DeathCause: String, Codable, Sendable, CaseIterable {
    case wolves, poison, whitewolf, grief, hunter, vote, ritter, admin

    public var label: String {
        switch self {
        case .wolves: "von den Werwölfen gefressen"
        case .poison: "von der Hexe vergiftet"
        case .whitewolf: "vom Weißen Werwolf getötet"
        case .grief: "aus Liebeskummer gestorben"
        case .hunter: "vom Jäger erschossen"
        case .vote: "vom Dorf verurteilt"
        case .ritter: "am rostigen Schwert gestorben"
        case .admin: "vom Erzähler getötet"
        }
    }
}

public struct Player: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    /// aktuelle Rolle (kann sich durch den Dieb oder den Erzähler ändern)
    public var role: RoleId
    /// Rolle beim Verteilen
    public var startRole: RoleId
    public var alive = true
    /// vom Erzähler aus der Runde entfernt (ohne Rolleneffekte)
    public var removed = false
    /// vom Urwolf infiziert: zählt als Werwolf
    public var infected = false
    /// darf abstimmen (Dorfdepp verliert das Recht)
    public var canVote = true
    public var deathCause: DeathCause?
}

public struct Death: Codable, Sendable, Equatable {
    public let id: String
    public let cause: DeathCause
}

public enum StepKind: String, Codable, Sendable, CaseIterable {
    case nightStart = "night_start"
    case thief, cupid, lovers, wildchild
    case seer
    case seerResult = "seer_result"
    case fox
    case foxResult = "fox_result"
    case guardian = "guard"
    case wolves, urwolf, whitewolf
    case witchHeal = "witch_heal"
    case witchPoison = "witch_poison"
    case generic, dawn, bear
    case captainElection = "captain_election"
    case vote, announce, hunter, successor
    case gameOver = "game_over"
}

public struct Step: Codable, Sendable, Equatable {
    public var kind: StepKind
    /// betroffener Spieler (Jäger, alter Hauptmann, Ziel der Seherin …)
    public var pid: String?
    /// Rolle bei generischen Schritten
    public var role: RoleId?
    /// Vorlesetext bei Verkündungen
    public var text: String?
    /// Hinweis nur für den Erzähler
    public var hint: String?
    /// Folgeschritte, die nach diesem Schritt dran sind
    public var followups: [Step]?
    /// Ergebnis-Daten (Seherin/Fuchs)
    public var result: Bool?
    /// Tote, die dieser Schritt verkündet
    public var deaths: [Death]?

    init(
        _ kind: StepKind, pid: String? = nil, role: RoleId? = nil, text: String? = nil, hint: String? = nil,
        followups: [Step]? = nil, result: Bool? = nil, deaths: [Death]? = nil
    ) {
        self.kind = kind
        self.pid = pid
        self.role = role
        self.text = text
        self.hint = hint
        self.followups = followups
        self.result = result
        self.deaths = deaths
    }
}

public enum Winner: String, Codable, Sendable, CaseIterable {
    case dorf, werwolf, liebespaar, weisserwolf, niemand

    public var label: String {
        switch self {
        case .dorf: "Das Dorf hat gewonnen!"
        case .werwolf: "Die Werwölfe haben gewonnen!"
        case .liebespaar: "Das Liebespaar hat gewonnen!"
        case .weisserwolf: "Der Weiße Werwolf hat gewonnen!"
        case .niemand: "Niemand hat überlebt."
        }
    }
}

/// Team am Spielende (für die Auflösung)
public enum FinalTeam: String, Sendable {
    case dorf, werwolf, solo, liebespaar
}

public struct NightData: Codable, Sendable, Equatable {
    public var wolfTarget: String?
    public var protected: String?
    public var infected: String?
    public var healed = false
    public var poisoned: String?
    public var whiteTarget: String?
}

public struct Potions: Codable, Sendable, Equatable {
    public var heal = true
    public var poison = true
}

public struct Tetanus: Codable, Sendable, Equatable {
    public let id: String
    public let night: Int
}

public enum Phase: String, Codable, Sendable {
    case night, day, over
}

public struct GameState: Codable, Sendable, Equatable {
    public var version = 1
    public var players: [Player]
    public var settings: Settings
    /// übrige Karten für den Dieb
    public var extraCards: [RoleId]
    public var night = 0
    public var day = 0
    public var phase = Phase.night
    public var current = Step(.nightStart)
    public var queue: [Step] = []
    /// erledigte Schritte in der aktuellen Phase (Fortschrittsbalken)
    public var phaseDone = 0
    /// immer genau zwei Spieler oder nil
    public var lovers: [String]?
    public var captain: String?
    public var potions = Potions()
    public var urwolfUsed = false
    public var foxActive = true
    public var guardLast: String?
    public var wildChildModel: String?
    public var wildChildTurned = false
    /// Die Alte hat ihren ersten Angriff schon überlebt
    public var alteHit = false
    /// Alte, die ihren ersten Angriff schon überlebt haben (bei mehreren Alten)
    public var alteHits: [String]?
    /// Dorfdepp wurde schon aufgedeckt
    public var idiotRevealed = false
    /// Die Alte wurde vom Dorf getötet: alle Dorf-Fähigkeiten weg
    public var powersLost = false
    /// Werwolf, der am Schwert des Ritters stirbt
    public var tetanus: Tetanus?
    public var nightData = NightData()
    /// Vorlesetext „… schließe deine Augen“, der vor dem nächsten Schritt kommt
    public var sleepText = ""
    public var winner: Winner?
    public var log: [String] = []

    init(players: [Player], settings: Settings, extraCards: [RoleId]) {
        self.players = players
        self.settings = settings
        self.extraCards = extraCards
    }
}

// MARK: - Abfragen

public extension GameState {
    func player(_ id: String?) -> Player? {
        guard let id else { return nil }
        return players.first { $0.id == id }
    }

    func nameOf(_ id: String?) -> String {
        player(id)?.name ?? "?"
    }

    var inGame: [Player] { players.filter { !$0.removed } }

    var alivePlayers: [Player] { players.filter { $0.alive && !$0.removed } }

    func isWerewolf(_ p: Player) -> Bool {
        if p.infected { return true }
        if p.role == .wildeskind && wildChildTurned { return true }
        return p.role.def.team == .werwolf || p.role == .weisserwolf
    }

    /// Team am Spielende (für die Auflösung)
    func finalTeam(_ p: Player) -> FinalTeam {
        if let lovers, lovers.contains(p.id), loversMixed { return .liebespaar }
        if p.role == .weisserwolf { return .solo }
        return isWerewolf(p) ? .werwolf : .dorf
    }

    /// Hat diese Person gewonnen?
    func isWinner(_ p: Player) -> Bool {
        if p.removed { return false }
        let team = finalTeam(p)
        switch winner {
        case .dorf: return team == .dorf
        case .werwolf: return team == .werwolf
        case .liebespaar: return team == .liebespaar
        case .weisserwolf: return p.role == .weisserwolf
        case .niemand, nil: return false
        }
    }

    /// Rollen im Spiel (für die Rollenhilfe), in fester Reihenfolge
    var rolesInGame: [RoleId] {
        let present = Set(inGame.map(\.role)).union(extraCards)
        return RoleId.allCases.filter(present.contains)
    }

    /// lebende Sitznachbarn (links = nächster in der Liste, rechts = vorheriger)
    func neighbors(_ id: String) -> (left: Player?, right: Player?) {
        let all = inGame
        guard let idx = all.firstIndex(where: { $0.id == id }) else { return (nil, nil) }
        let n = all.count
        func search(_ direction: Int) -> Player? {
            for i in 1..<max(n, 1) {
                let p = all[((idx + direction * i) % n + n) % n]
                if p.alive && p.id != id { return p }
            }
            return nil
        }
        return (search(1), search(-1))
    }

    /// Opfer der Werwölfe nach Schutz und Infektion (das sieht die Hexe)
    var wolfVictim: String? {
        guard let target = nightData.wolfTarget else { return nil }
        if nightData.protected == target || nightData.infected == target { return nil }
        guard let p = player(target), p.alive, !p.removed else { return nil }
        return target
    }

    func checkWinner() -> Winner? {
        let alive = alivePlayers
        if alive.isEmpty { return .niemand }
        if let lovers, alive.count == 2, alive.allSatisfy({ lovers.contains($0.id) }), loversMixed {
            return .liebespaar
        }
        let wolves = alive.filter(isWerewolf)
        let white = alive.contains { $0.role == .weisserwolf }
        if alive.count == 1 && alive[0].role == .weisserwolf { return .weisserwolf }
        if wolves.isEmpty { return .dorf }
        if wolves.count == alive.count && !white { return .werwolf }
        return nil
    }
}

extension GameState {
    var loversMixed: Bool {
        guard let lovers, lovers.count == 2, let a = player(lovers[0]), let b = player(lovers[1]) else { return false }
        return isWerewolf(a) != isWerewolf(b) || a.role == .weisserwolf || b.role == .weisserwolf
    }

    /// Hat die Rolle (noch) ihre Fähigkeit? Dorf-Rollen verlieren sie durch Die Alte.
    func hasPower(_ p: Player) -> Bool {
        !(powersLost && p.role.def.team == .dorf && !isWerewolf(p))
    }

    /// alle lebenden Spieler mit dieser Rolle, die ihre Fähigkeit noch haben (Mehrfach-Rollen handeln gemeinsam)
    func powered(_ role: RoleId) -> [Player] {
        alivePlayers.filter { $0.role == role && hasPower($0) }
    }

    func aliveWithRole(_ role: RoleId) -> Player? {
        alivePlayers.first { $0.role == role }
    }
}

// MARK: - Texte

func joinNames(_ names: [String]) -> String {
    guard names.count > 1, let last = names.last else { return names.first ?? "" }
    return names.dropLast().joined(separator: ", ") + " und " + last
}

func groupNames(_ players: [Player]) -> String {
    let names = players.map(\.name)
    return names.count > 1 ? "\(joinNames(names)) (gemeinsam)" : (names.first ?? "?")
}

func joinLines(_ lines: [String]) -> String {
    lines.filter { !$0.isEmpty }.joined(separator: "\n")
}

extension RoleId {
    var label: String { "\(def.emoji) \(def.name)" }
}

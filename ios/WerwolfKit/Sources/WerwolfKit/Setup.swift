import Foundation

// Spielerliste, Rollenauswahl und ihre Prüfung vor dem Start (ohne UI)

public struct RosterPlayer: Codable, Sendable, Equatable, Identifiable {
    public let id: String
    public var name: String
    /// spielt in der nächsten Runde mit
    public var active: Bool

    public init(id: String = UUID().uuidString.lowercased(), name: String, active: Bool = true) {
        self.id = id
        self.name = name
        self.active = active
    }
}

/// Geheime Voreinstellung: feste Rollen für einzelne Personen (gilt nur für die nächste Runde)
public struct Preset: Codable, Sendable, Equatable {
    public var active = false
    /// Spieler-ID → feste Rolle
    public var roles: [String: RoleId] = [:]

    public init(active: Bool = false, roles: [String: RoleId] = [:]) {
        self.active = active
        self.roles = roles
    }
}

public struct Roster: Codable, Sendable, Equatable {
    /// v2: Standards an die Anleitung angepasst (Verliebte zeigen keine Karten, Jäger nur bei Wölfen/Dorf)
    static let currentSettingsVersion = 2

    public static let defaultRoles: RoleCounts = [
        .werwolf: 2, .seherin: 1, .hexe: 1, .jaeger: 1, .amor: 1, .dorfbewohner: 2,
    ]

    public var players: [RosterPlayer] = []
    public var roles: RoleCounts = defaultRoles
    /// zuletzt selbst eingestellte Rollen – Grundlage für die automatische Anpassung
    public var roleBase: RoleCounts?
    public var settings = Settings()
    public var preset = Preset()
    /// Version der gespeicherten Hausregeln (für einmalige Umstellungen)
    public var settingsVersion = currentSettingsVersion

    public init(
        players: [RosterPlayer] = [], roles: RoleCounts = defaultRoles, settings: Settings = Settings(),
        preset: Preset = Preset()
    ) {
        self.players = players
        self.roles = roles
        self.settings = settings
        self.preset = preset
    }

    /// Liest auch ältere und unvollständige Daten
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        players = (try? c.decodeIfPresent([RosterPlayer].self, forKey: .players)) ?? []
        roles = (try? c.decodeIfPresent(RoleCounts.self, forKey: .roles)) ?? Self.defaultRoles
        roleBase = try? c.decodeIfPresent(RoleCounts.self, forKey: .roleBase)
        settings = (try? c.decodeIfPresent(Settings.self, forKey: .settings)) ?? Settings()
        let version = (try? c.decodeIfPresent(Int.self, forKey: .settingsVersion)) ?? 1
        if version != Self.currentSettingsVersion {
            settings.loversShowCards = false
            settings.hunterAlways = false
        }
        preset = (try? c.decodeIfPresent(Preset.self, forKey: .preset)) ?? Preset()
        settingsVersion = Self.currentSettingsVersion
    }

    public var activePlayers: [RosterPlayer] { players.filter(\.active) }
}

// MARK: - Prüfung

public struct SetupCheck: Sendable, Equatable {
    public let ok: Bool
    public let message: String
    public let playerCount: Int
    public let cardCount: Int
    public let needed: Int
}

public func deckFromRoles(_ roles: RoleCounts) -> [RoleId] {
    RoleId.allCases.flatMap { Array(repeating: $0, count: max(0, roles[$0] ?? 0)) }
}

public extension Roster {
    func validate() -> SetupCheck {
        let players = activePlayers
        let deck = deckFromRoles(roles)
        let needed = requiredCards(playerCount: players.count, deck: deck)
        func result(_ ok: Bool, _ message: String) -> SetupCheck {
            SetupCheck(ok: ok, message: message, playerCount: players.count, cardCount: deck.count, needed: needed)
        }
        if players.count < 4 {
            return result(false, "Mindestens 4 Spieler nötig (aktuell \(players.count)).")
        }
        let names = players.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        var seen: [String: Int] = [:]
        for (i, name) in names.enumerated() {
            if let first = seen[name] {
                return result(false, "Der Name „\(players[first].name)“ kommt doppelt vor.")
            }
            seen[name] = i
        }
        let diff = needed - deck.count
        if diff != 0 {
            let thief = deck.contains(.dieb) ? " (mit Dieb: Spieler + 2 Karten)" : ""
            if diff > 0 {
                let missing = diff == 1 ? "fehlt 1 Rolle" : "fehlen \(diff) Rollen"
                return result(false, "\(players.count) Spieler, aber nur \(deck.count) Rollen\(thief). Es \(missing).")
            }
            let extra = diff == -1 ? "1 Rolle ist" : "\(-diff) Rollen sind"
            return result(false, "\(players.count) Spieler, aber \(deck.count) Rollen\(thief). \(extra) zu viel.")
        }
        guard deck.contains(where: { $0.def.team == .werwolf || $0 == .weisserwolf }) else {
            return result(false, "Es muss mindestens einen Werwolf geben.")
        }
        return result(true, "\(players.count) Spieler, \(deck.count) Rollen – passt!")
    }

    // MARK: Voreinstellung

    /// Nur gültige Voreinstellungen: Person spielt mit und die Rolle ist in den Zählern noch frei.
    /// Zuteilungen, die nicht mehr passen (Zähler geändert, Person setzt aus), fallen weg.
    var validPreset: [String: RoleId] {
        var left = roles
        var out: [String: RoleId] = [:]
        for p in activePlayers {
            guard let role = preset.roles[p.id], let n = left[role], n > 0 else { continue }
            left[role] = n - 1
            out[p.id] = role
        }
        return out
    }

    /// Rollen, die für eine Person noch wählbar sind (ohne ihre eigene aktuelle Wahl mitzuzählen)
    func freeRoles(for playerId: String) -> [RoleId] {
        var left = roles
        for (id, role) in validPreset where id != playerId { left[role, default: 0] -= 1 }
        return RoleId.allCases.filter { (left[$0] ?? 0) > 0 }
    }

    /// Kartenstapel in Spielerreihenfolge (Karte i = Spieler i, Rest = Dieb-Zusatzkarten).
    /// Feste Rollen gehen an ihre Personen, alles andere wird gemischt.
    func orderedDeck(usePreset: Bool, rng: () -> Double = { .random(in: 0..<1) }) -> [RoleId] {
        var deck = deckFromRoles(roles)
        let fixed = usePreset ? validPreset : [:]
        for role in fixed.values {
            if let i = deck.firstIndex(of: role) { deck.remove(at: i) }
        }
        var rest = shuffled(deck, rng: rng)[...]
        let ordered = activePlayers.compactMap { fixed[$0.id] ?? rest.popFirst() }
        return ordered + rest
    }

    // MARK: Rollen einstellen

    /// Zähler einer Rolle von Hand setzen
    mutating func setCount(_ id: RoleId, _ n: Int) {
        let before = roles[id] ?? 0
        roles[id] = max(0, min(id.def.single ? 1 : 40, n))
        // Anleitung: Mit dem Dieb kommen zwei zusätzliche Dorfbewohner-Karten ins Spiel
        if id == .dieb {
            let now = roles[.dieb] ?? 0
            let villagers = roles[.dorfbewohner] ?? 0
            if before == 0 && now == 1 { roles[.dorfbewohner] = villagers + 2 }
            if before == 1 && now == 0 { roles[.dorfbewohner] = max(0, villagers - 2) }
        }
        roles = roles.filter { $0.value > 0 }
        roleBase = roles
    }

    /// Vorschlag für die aktuelle Spielerzahl übernehmen
    mutating func applySuggestion() {
        roles = suggestRoles(activePlayers.count)
        roleBase = roles
    }

    /// Rollen an eine neue Spielerzahl anpassen (Grundlage: letzte eigene Einstellung)
    mutating func refitRoles() {
        let count = activePlayers.count
        guard count >= 4 else { return }
        let base = roleBase ?? roles
        roleBase = base
        roles = fitRoles(base, count)
    }
}

/// Sitzreihenfolge durch Antippen: Angetippte zuerst (in Tipp-Reihenfolge), alle anderen dahinter wie bisher
public func orderByTaps(_ players: [RosterPlayer], _ taps: [String]) -> [RosterPlayer] {
    let first = taps.compactMap { id in players.first { $0.id == id } }
    return first + players.filter { !taps.contains($0.id) }
}

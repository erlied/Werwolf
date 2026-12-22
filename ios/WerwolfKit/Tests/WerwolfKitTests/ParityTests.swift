import Foundation
import Testing

@testable import WerwolfKit

// Abgleich mit der ursprünglichen TypeScript-Logik: Zufallsspiele und Setup-Fälle aus e2e/parity.sh.
// WERWOLF_PARITY=<ordner> nimmt statt der mitgelieferten Datei frisch erzeugte Daten.

private typealias JSON = [String: Any]

private func load(_ name: String) throws -> Any {
    if let folder = ProcessInfo.processInfo.environment["WERWOLF_PARITY"] {
        return try JSONSerialization.jsonObject(with: Data(contentsOf: URL(filePath: folder).appending(path: name)))
    }
    return try JSONSerialization.jsonObject(with: fixture(name))
}

private func decode<T: Decodable>(_ type: T.Type, _ json: Any) throws -> T {
    try JSONDecoder().decode(type, from: JSONSerialization.data(withJSONObject: json, options: .fragmentsAllowed))
}

private extension Input {
    init(_ json: JSON) {
        self =
            switch json["type"] as? String {
            case "players": .players(json["ids"] as? [String] ?? [])
            case "option": .option(json["id"] as? String ?? "")
            default: .next
            }
    }
}

private func string(_ json: Any?) -> String? { json as? String }

@Suite("Abgleich mit der TypeScript-Fassung") struct ParityTests {
    @Test("Zufallsspiele: Zustand, Protokoll, Texte und Eingaben sind gleich") func games() throws {
        let games = try #require(try load("games.json") as? [JSON])
        #expect(!games.isEmpty)
        for game in games { try replay(game) }
    }

    private func replay(_ game: JSON) throws {
        let players = try #require(game["players"] as? [[String: String]])
        let deck = try decode([RoleId].self, #require(game["deck"]))
        var store = GameStore(
            try GameState.newGame(
                players: players.map { (id: $0["id"] ?? "", name: $0["name"] ?? "") }, deck: deck,
                settings: decode(Settings.self, #require(game["settings"]))))
        var expected: JSON = [:]
        for (i, step) in try #require(game["steps"] as? [JSON]).enumerated() {
            let at: Comment = "Spiel \(game["seed"] ?? "?"), Schritt \(i): \(step["a"] ?? "Start")"
            if let action = step["a"] as? JSON {
                let changed = try run(action, &store)
                #expect(changed == step["changed"] as? Bool, at)
            }
            expected.merge(try #require(step["set"] as? JSON)) { $1 }
            expected["log"] = store.state.log
            try #require(store.state == (try decode(GameState.self, expected)), at)
            #expect(store.past.count == step["past"] as? Int, at)
            #expect(store.state.log.count == step["logCount"] as? Int, at)
            let tail = step["logTail"] as? [String] ?? []
            #expect(store.state.log.suffix(tail.count) == tail[...], at)
            try comparePrompt(store.state, #require(step["prompt"] as? JSON), at)
            try compareQueries(store.state, #require(step["x"] as? JSON), at)
        }
    }

    private func run(_ a: JSON, _ store: inout GameStore) throws -> Bool {
        let id = string(a["id"]) ?? ""
        switch string(a["do"]) {
        case "submit":
            let input = Input(try #require(a["input"] as? JSON))
            return store.apply { $0.submit(input) }
        case "remove": return store.apply { $0.removingPlayer(id) }
        case "kill": return store.apply { $0.killingPlayer(id) }
        case "revive": return store.apply { $0.revivingPlayer(id) }
        case "role":
            let role = try #require(RoleId(rawValue: string(a["role"]) ?? ""))
            return store.apply { $0.changingRole(id, to: role) }
        case "skip": return store.apply { $0.skippingStep() }
        case "phase": return store.apply { $0.switchingPhase(toNight: string(a["to"]) == "night") }
        default: return store.undo()
        }
    }

    private func comparePrompt(_ state: GameState, _ json: JSON, _ at: Comment) throws {
        let p = state.prompt
        #expect(p.kind.rawValue == string(json["kind"]), at)
        #expect(p.phaseLabel == string(json["phaseLabel"]), at)
        #expect(p.title == string(json["title"]), at)
        #expect(p.emoji == string(json["emoji"]), at)
        #expect(p.icon == string(json["icon"]), at)
        #expect(p.read == string(json["read"]), at)
        // Ohne passenden Spieler zeigte die Web-Fassung wörtlich „undefined“, hier steht „?“
        #expect(p.hint == string(json["hint"])?.replacingOccurrences(of: "undefined", with: "?"), at)
        #expect(abs(p.progress - (json["progress"] as? Double ?? -1)) < 1e-9, at)
        let big = json["big"] as? JSON
        #expect(p.big?.emoji == string(big?["emoji"]), at)
        #expect(p.big?.label == string(big?["label"]), at)
        #expect(p.big?.icon == string(big?["icon"]), at)
        let input = try #require(json["input"] as? JSON)
        switch p.input {
        case .next: #expect(string(input["type"]) == "next", at)
        case .players(let pick):
            #expect(string(input["type"]) == "players", at)
            #expect(pick.min == input["min"] as? Int && pick.max == input["max"] as? Int, at)
            #expect(pick.candidates == input["candidates"] as? [String], at)
            #expect(pick.noneLabel == string(input["noneLabel"]), at)
            for sample in json["confirm"] as? [JSON] ?? [] {
                let ids = sample["ids"] as? [String] ?? []
                // Leere Auswahl gibt es nur, wo „Niemand“ wählbar ist
                if ids.isEmpty && pick.noneLabel == nil { continue }
                #expect(state.confirmText(ids) == string(sample["text"]), at)
            }
        case .options(let options):
            let expected = input["options"] as? [JSON] ?? []
            #expect(string(input["type"]) == "options", at)
            #expect(options.map(\.id) == expected.map { string($0["id"]) }, at)
            #expect(options.map(\.label) == expected.map { string($0["label"]) }, at)
            #expect(options.map(\.emoji) == expected.map { string($0["emoji"]) }, at)
            #expect(options.map(\.icon) == expected.map { string($0["icon"]) }, at)
            #expect(options.map(\.primary) == expected.map { $0["primary"] as? Bool ?? false }, at)
        }
    }

    private func compareQueries(_ state: GameState, _ json: JSON, _ at: Comment) throws {
        #expect(state.wolfVictim == string(json["victim"]), at)
        #expect(state.checkWinner()?.rawValue == string(json["winner"]), at)
        #expect(state.players.map { state.finalTeam($0).rawValue } == json["teams"] as? [String], at)
        let neighbors = (json["neighbors"] as? [[Any]] ?? []).map { $0.map(string) }
        #expect(state.players.map { p in [state.neighbors(p.id).left?.id, state.neighbors(p.id).right?.id] } == neighbors, at)
    }

    @Test("Spieler, Rollen, Voreinstellung und Reihenfolge") func setup() throws {
        let json = try #require(try load("setup.json") as? JSON)
        for (i, c) in try #require(json["cases"] as? [JSON]).enumerated() {
            let at: Comment = "Fall \(i)"
            var roster = try decode(Roster.self, #require(c["roster"]))
            roster.settingsVersion = 2
            let count = roster.activePlayers.count
            if let fit = c["fit"] as? [String: Int] {
                #expect(try fitRoles(decode(RoleCounts.self, #require(c["base"])), count) == decode(RoleCounts.self, fit), at)
                #expect(try suggestRoles(count) == decode(RoleCounts.self, #require(c["suggest"])), at)
            }
            let check = roster.validate()
            let wanted = try #require(c["check"] as? JSON)
            #expect(check.ok == wanted["ok"] as? Bool, at)
            #expect(check.message == string(wanted["message"]), at)
            #expect(check.playerCount == wanted["playerCount"] as? Int, at)
            #expect(check.cardCount == wanted["cardCount"] as? Int, at)
            #expect(check.needed == wanted["needed"] as? Int, at)
            #expect(try deckFromRoles(roster.roles) == decode([RoleId].self, #require(c["deck"])), at)
            #expect(try roster.validPreset == decode([String: RoleId].self, #require(c["validPreset"])), at)
            #expect(try roster.players.map { roster.freeRoles(for: $0.id) } == decode([[RoleId]].self, #require(c["free"])), at)
            if let decks = c["decks"] as? JSON {
                var randoms = try decode([Double].self, #require(c["randoms"]))[...]
                let rng = { randoms.popFirst() ?? 0 }
                #expect(try roster.orderedDeck(usePreset: true, rng: rng) == decode([RoleId].self, #require(decks["preset"])), at)
                #expect(try roster.orderedDeck(usePreset: false, rng: rng) == decode([RoleId].self, #require(decks["random"])), at)
                #expect(randoms.isEmpty, at)
            }
            #expect(orderByTaps(roster.players, c["taps"] as? [String] ?? []).map(\.id) == c["ordered"] as? [String], at)
        }
        for p in try #require(json["patterns"] as? [JSON]) {
            let times = try decode([Double].self, #require(p["times"]))
            #expect(SecretPattern.matches(times.map { $0 / 1000 }) == p["ok"] as? Bool, "\(times)")
        }
        #expect((0...40).map(wolfCount) == json["wolfCount"] as? [Int])
    }

    @Test("Rollentexte, Teams, Todesarten und Siegertexte") func texts() throws {
        let json = try #require(try JSONSerialization.jsonObject(with: fixture("roles.json")) as? JSON)
        let roles = try #require(json["roles"] as? [JSON])
        #expect(RoleDef.all.map(\.id.rawValue) == roles.map { string($0["id"]) })
        for (role, wanted) in zip(RoleDef.all, roles) {
            #expect(role.name == string(wanted["name"]))
            #expect(role.emoji == string(wanted["emoji"]))
            #expect(role.team.rawValue == string(wanted["team"]))
            #expect(role.expansion == wanted["expansion"] as? Bool)
            #expect(role.short == string(wanted["short"]))
            #expect(role.description == string(wanted["description"]))
            #expect(role.single == (wanted["single"] as? Bool ?? false))
        }
        let causes = Dictionary(uniqueKeysWithValues: DeathCause.allCases.map { ($0.rawValue, $0.label) })
        #expect(causes == json["causes"] as? [String: String])
        let winners = Dictionary(uniqueKeysWithValues: Winner.allCases.map { ($0.rawValue, $0.label) })
        #expect(winners == json["winners"] as? [String: String])
        let teams = Dictionary(uniqueKeysWithValues: Team.allCases.map { ($0.rawValue, $0.label) })
        #expect(teams == json["teams"] as? [String: String])
    }
}

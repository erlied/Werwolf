import Foundation
import Testing

@testable import WerwolfKit

@MainActor
@Suite("App-Zustand und Speicher") struct AppModelTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)

    private func launch() -> AppModel { AppModel(storage: Storage(directory: folder)) }

    private func fill(_ m: AppModel, _ count: Int) {
        m.roster.players = names.prefix(count).map { RosterPlayer(id: $0.lowercased(), name: " \($0) ") }
    }

    @Test("Rollen folgen der Spielerzahl, ausgehend von der eigenen Einstellung") func autoFit() {
        let m = launch()
        #expect(m.roster.roles == Roster.defaultRoles)
        fill(m, 3)
        #expect(m.roster.roles == Roster.defaultRoles)
        fill(m, 5)
        #expect(m.roster.roles == fitRoles(Roster.defaultRoles, 5))
        fill(m, 10)
        #expect(m.roster.roles == fitRoles(Roster.defaultRoles, 10))
        m.roster.setCount(.fuchs, 1)
        let own = m.roster.roles
        #expect(own[.fuchs] == 1)
        m.roster.players[0].active = false
        #expect(m.roster.roles == fitRoles(own, 9))
        #expect(m.roster.roleBase == own)
    }

    @Test("Ganze Runde: Start, Verteilen, Spiel, Neustart der App, Fortsetzen") func round() throws {
        var m = launch()
        fill(m, 8)
        m.roster.preset = Preset(active: true, roles: ["ben": .seherin])
        m.show(.setup)
        #expect(m.screen == .setup && m.direction == .forward)
        m.startGame()
        #expect(m.screen == .deal)
        #expect(m.session?.store.state.players[1].role == .seherin)
        #expect(m.session?.store.state.players[1].name == "Ben")
        #expect(!m.roster.preset.active)
        #expect(m.roster.preset.roles == ["ben": .seherin])
        m.setDealIndex(3)
        m.flush()

        m = launch()
        #expect(m.screen == .start)
        #expect(m.saved?.dealIndex == 3)
        #expect(!m.roster.preset.active)
        m.resume()
        #expect(m.screen == .deal && m.saved == nil)
        m.finishDealing()
        #expect(m.screen == .ready)
        m.backToDealing()
        #expect(m.screen == .deal && m.direction == .back && m.session?.dealIndex == 3)
        m.finishDealing()
        m.beginNight()
        #expect(m.screen == .game)
        #expect(m.perform { $0.submit(.next) })
        #expect(!m.perform { $0.submit(.option("quatsch")) })
        m.flush()

        m = launch()
        m.resume()
        #expect(m.session?.store.past.count == 1)
        m.undo()
        #expect(m.session?.store.state.current.kind == .nightStart)
        m.endSession(to: .setup)
        #expect(m.screen == .setup && m.saved == nil)
        m.flush()
        #expect(launch().saved == nil)
    }

    @Test("Beendete Runde wird beim Start verworfen") func finished() throws {
        var m = launch()
        fill(m, 4)
        m.startGame()
        m.finishDealing()
        m.beginNight()
        #expect(m.perform { s in s.players.first { !s.isWerewolf($0) }.flatMap { s.removingPlayer($0.id) } })
        for _ in 0..<3 where m.screen == .game {
            m.perform { s in s.alivePlayers.first { !s.isWerewolf($0) }.flatMap { s.removingPlayer($0.id) } }
        }
        #expect(m.screen == .end)
        m.flush()
        m = launch()
        #expect(m.saved == nil && m.screen == .start)
        m.flush()
        #expect(Storage(directory: folder).loadSession() == nil)
    }

    @Test("Nur 60 Rückgängig-Schritte werden gespeichert, im Speicher bleiben 150") func undoLimit() throws {
        var store = GameStore(try Play([.werwolf, .dorfbewohner, .dorfbewohner, .seherin]).state)
        for i in 0..<200 { store.apply { $0.changingRole("ben", to: i.isMultiple(of: 2) ? .amor : .hexe) } }
        #expect(store.past.count == 150)
        let storage = Storage(directory: folder)
        storage.save(Session(store: store, screen: .game))
        storage.flush()
        #expect(storage.loadSession()?.store.past.count == 60)
        #expect(storage.loadSession()?.store.state == store.state)
    }

    @Test("Daten der Web-Fassung: alte Hausregeln werden umgestellt, Fehlendes ergänzt") func webImport() throws {
        let old = #"{"players":[{"id":"1","name":"Mia","active":false}],"roles":{"werwolf":1,"dieb":1},"settings":{"revealRoles":false,"loversShowCards":true,"hunterAlways":true}}"#
        let r = try #require(Storage.decodeRoster(Data(old.utf8)))
        #expect(r.players == [RosterPlayer(id: "1", name: "Mia", active: false)])
        #expect(r.roles == [.werwolf: 1, .dieb: 1])
        #expect(r.settings == Settings(revealRoles: false))
        #expect(r.preset == Preset())
        let new = #"{"settings":{"loversShowCards":true},"settingsVersion":2}"#
        #expect(Storage.decodeRoster(Data(new.utf8))?.settings == Settings(loversShowCards: true))
        #expect(Storage.decodeRoster(Data("kaputt".utf8)) == nil)
    }

    @Test("Übernahme der Web-Daten beim ersten Start") func adopt() throws {
        let m = launch()
        let store = GameStore(try Play([.werwolf, .dorfbewohner, .dorfbewohner, .seherin]).state)
        #expect(Storage(directory: folder).isEmpty)
        m.adopt(roster: Roster(players: [RosterPlayer(id: "1", name: "Mia")]), session: Session(store: store))
        #expect(m.saved?.store == store)
        m.flush()
        #expect(!Storage(directory: folder).isEmpty)
        #expect(launch().roster.players.map(\.name) == ["Mia"])
        #expect(launch().saved?.store == store)
    }

    @Test("Übernahme lässt von Hand eingestellte Rollen unverändert") func adoptKeepsRoles() {
        var old = Roster(players: names.prefix(8).map { RosterPlayer(id: $0, name: $0) })
        old.roles = [.werwolf: 3, .seherin: 1, .dorfbewohner: 4]
        old.roleBase = old.roles
        let m = launch()
        m.adopt(roster: old, session: nil)
        #expect(m.roster.roles == old.roles)
        m.flush()
        #expect(launch().roster.roles == old.roles)
        // Danach passt sich alles wieder wie gewohnt an
        m.roster.players[0].active = false
        #expect(m.roster.roles == fitRoles(old.roles, 7))
    }
}

import Foundation
import Testing

@testable import WerwolfKit

private func roster(_ preset: [String: RoleId] = [:], eActive: Bool = true) -> Roster {
    Roster(
        players: ["a", "b", "c", "d", "e"].map {
            RosterPlayer(id: $0, name: $0.uppercased(), active: $0 != "e" || eActive)
        },
        roles: [.werwolf: 1, .seherin: 1, .hexe: 1, .dorfbewohner: 2],
        preset: Preset(active: true, roles: preset)
    )
}

@Suite("Voreinstellung") struct PresetTests {
    @Test("gibt festen Personen ihre Rolle, Rest gemischt") func fixed() {
        for _ in 0..<20 {
            let deck = roster(["b": .seherin, "d": .werwolf]).orderedDeck(usePreset: true)
            #expect(deck[1] == .seherin)
            #expect(deck[3] == .werwolf)
            #expect(deck.map(\.rawValue).sorted() == ["dorfbewohner", "dorfbewohner", "hexe", "seherin", "werwolf"])
        }
    }

    @Test("ignoriert Voreinstellung im Zufallsmodus") func random() {
        let second = (0..<40).map { _ in roster(["b": .seherin]).orderedDeck(usePreset: false)[1] }
        #expect(Set(second).count > 1)
    }

    @Test("verwirft Zuteilungen, die nicht mehr passen") func invalid() {
        // zwei Seherinnen, aber nur eine in den Zählern; e setzt aus
        let r = roster(["a": .seherin, "b": .seherin, "e": .hexe], eActive: false)
        #expect(r.validPreset == ["a": .seherin])
    }

    @Test("bietet nur freie Rollen an") func free() {
        let r = roster(["a": .seherin, "b": .werwolf])
        #expect(r.freeRoles(for: "c") == [.dorfbewohner, .hexe])
        #expect(r.freeRoles(for: "a").contains(.seherin))
    }
}

@Suite("Gesten") struct GestureTests {
    private func pattern(_ ms: Double...) -> Bool { SecretPattern.matches(ms.map { $0 / 1000 }) }

    @Test("erkennt tapp tapp – tapp tapp – tapp tapp") func secret() {
        #expect(pattern(0, 150, 800, 950, 1600, 1750))
        var p = SecretPattern()
        #expect([0, 0.15, 0.8, 0.95, 1.6, 1.75, 1.9].map { p.tap(at: $0) } == [false, false, false, false, false, true, false])
    }

    @Test("lehnt gleichmäßiges Tippen und zu lange Pausen ab") func noSecret() {
        #expect(!pattern(0, 150, 300, 450, 600, 750))
        #expect(!pattern(0, 150, 3000, 3150, 3800, 3950))
        #expect(!pattern(0, 150, 800, 950))
    }

    @Test("zwei Finger, dreimal tippen") func twoFingers() {
        func run(_ taps: [(fingers: Int, down: Double, up: Double)]) -> [Bool] {
            var g = TwoFingerTripleTap()
            return taps.map { tap in
                for n in 1...tap.fingers { g.touchesBegan(count: n, at: tap.down) }
                if tap.fingers > 1 { _ = g.touchesEnded(remaining: 1, at: tap.up) }
                return g.touchesEnded(remaining: 0, at: tap.up)
            }
        }
        #expect(run([(2, 0, 0.1), (2, 0.3, 0.4), (2, 0.6, 0.7)]) == [false, false, true])
        #expect(run([(2, 0, 0.1), (1, 0.3, 0.4), (2, 0.6, 0.7)]) == [false, false, false])
        #expect(run([(3, 0, 0.1), (3, 0.3, 0.4), (3, 0.6, 0.7)]) == [false, false, false])
        // zu langsam
        #expect(run([(2, 0, 0.1), (2, 0.8, 0.9), (2, 1.6, 1.7)]) == [false, false, false])
        #expect(run([(2, 0, 0.5), (2, 0.6, 0.7), (2, 0.8, 0.9)]) == [false, false, false])
    }

    @Test("Geschwindigkeit beim Loslassen: letzte 100 ms, Ruhe zählt als 0") func flick() {
        var m = FlickMeter()
        #expect(m.velocity(at: 0) == 0)
        for i in 0...10 { m.add(Double(i) * -10, at: Double(i) * 0.02) }
        #expect(abs(m.velocity(at: 0.21) + 500) < 1)
        #expect(m.velocity(at: 0.4) == 0)
    }

    @Test("Karte loslassen: Tipp wechselt, Schnippen hält oben, sonst fällt sie zurück") func card() {
        #expect(CardRelease.decide(moved: false, lifted: false, velocity: 0) == .up)
        #expect(CardRelease.decide(moved: false, lifted: true, velocity: 0) == .down)
        #expect(CardRelease.decide(moved: true, lifted: false, velocity: -600) == .up)
        #expect(CardRelease.decide(moved: true, lifted: true, velocity: -400) == .down)
        #expect(CardRelease.decide(moved: true, lifted: true, velocity: 900) == .down)
    }
}

@Suite("Rollen an Spielerzahl anpassen") struct FitTests {
    let base: RoleCounts = [.werwolf: 2, .seherin: 1, .hexe: 1, .jaeger: 1, .amor: 1, .dorfbewohner: 2]
    private func sum(_ r: RoleCounts) -> Int { r.values.reduce(0, +) }

    @Test("23 Spieler → 20 Spieler: Sonderrollen bleiben, Wölfe und Dorf passen sich an") func shrink() {
        let r23 = fitRoles(base, 23)
        #expect(r23 == [.werwolf: 5, .seherin: 1, .hexe: 1, .jaeger: 1, .amor: 1, .dorfbewohner: 14])
        #expect(fitRoles(r23, 20) == [.werwolf: 4, .seherin: 1, .hexe: 1, .jaeger: 1, .amor: 1, .dorfbewohner: 12])
    }

    @Test("zu wenige Plätze: Sonderrollen fallen weg (Amor zuerst), Seherin bleibt am längsten") func small() {
        #expect(fitRoles(base, 4) == [.werwolf: 1, .seherin: 1, .hexe: 1, .jaeger: 1])
    }

    @Test("Werwolf-Zahl nach Tabelle der Anleitung") func wolves() {
        #expect([7, 8, 11, 12, 18, 19, 23].map(wolfCount) == [1, 2, 2, 3, 3, 4, 5])
    }

    @Test("mit Dieb zwei Karten mehr, Urwolf zählt zu den Wölfen") func thief() {
        let r = fitRoles([.dieb: 1, .urwolf: 1, .werwolf: 1, .seherin: 1], 10)
        #expect(sum(r) == 12)
        #expect((r[.werwolf] ?? 0) + (r[.urwolf] ?? 0) == wolfCount(10))
    }

    @Test("Dieb einschalten bringt zwei Dorfbewohner mit, ausschalten nimmt sie weg") func thiefToggle() {
        var r = roster()
        r.setCount(.dieb, 1)
        #expect(r.roles[.dorfbewohner] == 4)
        #expect(r.roleBase == r.roles)
        r.setCount(.dieb, 5)
        #expect(r.roles[.dieb] == 1 && r.roles[.dorfbewohner] == 4)
        r.setCount(.dieb, 0)
        #expect(r.roles[.dorfbewohner] == 2 && r.roles[.dieb] == nil)
    }
}

@Suite("Reihenfolge antippen") struct OrderTests {
    private func ids(_ taps: String...) -> String {
        orderByTaps(roster().players, taps).map(\.id).joined()
    }

    @Test("setzt Angetippte nach oben, der Rest bleibt wie bisher") func order() {
        #expect(ids() == "abcde")
        #expect(ids("d") == "dabce")
        #expect(ids("d", "b") == "dbace")
        #expect(ids("e", "c", "a", "d", "b") == "ecadb")
    }

    @Test("verliert und verdoppelt niemanden") func unknown() {
        #expect(ids("weg", "c") == "cabde")
    }
}

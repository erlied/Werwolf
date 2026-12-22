import Foundation
import Testing

@testable import WerwolfKit

@Suite("Nachtreihenfolge") struct NightOrderTests {
    @Test("weckt die Rollen in Nacht 1 in der richtigen Reihenfolge") func t01() throws {
        var s = try Play([.dieb, .amor, .wildeskind, .seherin, .fuchs, .heiler, .werwolf, .urwolf, .hexe, .dorfbewohner, .dorfbewohner, .dorfbewohner], players: 10)
        let kinds = [s.kind] + s.queued
        #expect(
            kinds == [
                .nightStart, .thief, .cupid, .lovers, .wildchild, .seer, .fox, .guardian, .wolves, .urwolf,
                .witchHeal, .witchPoison,
            ])
        try s.next(.nightStart)
        #expect(s.kind == .thief)
    }

    @Test("weckt den Weißen Werwolf nur in geraden Nächten") func t02() throws {
        var s = try Play([.weisserwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner, .seherin])
        #expect(!s.queued.contains(.whitewolf))
        try s.switchPhase(toNight: true)
        #expect(s.night == 2)
        #expect(s.queued.contains(.whitewolf))
    }

    @Test("stellt dem Erzähler den Schlaftext vor den nächsten Schritt") func t03() throws {
        var s = try Play([.seherin, .werwolf, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.seer, "Ben")
        #expect(s.kind == .seerResult)
        #expect(s.prompt.big?.label.contains("Werwolf") == true)
        try s.next(.seerResult)
        #expect(s.kind == .wolves)
        #expect(s.prompt.read.hasPrefix("Seherin, schließe deine Augen."))
    }
}

@Suite("Liebespaar") struct LoversTests {
    // Anna Amor, Ben Werwolf, Cleo Dorf, Dana Dorf, Emil Dorf
    let deck: [RoleId] = [.amor, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner]

    @Test("Werwolf + Dorfbewohner: stirbt einer, stirbt der andere mit") func t04() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.cupid, "Ben", "Cleo")
        #expect(s.prompt.kind == .lovers)
        try s.next(.lovers)
        try s.pick(.wolves, "Dana")
        #expect(s.kind == .dawn)
        try s.next(.dawn)
        #expect(s.kind == .captainElection)
        try s.pick(.captainElection, "Emil")
        try s.pick(.vote, "Cleo")
        #expect(s.kind == .announce)
        #expect(try !s.alive("Cleo"))
        #expect(try !s.alive("Ben"))
        #expect(try s.player("ben").deathCause == .grief)
        #expect(s.current.text?.contains("Liebeskummer") == true)
        try s.next(.announce)
        // Ben war der einzige Werwolf → Dorf gewinnt
        #expect(s.phase == .over)
        #expect(s.winner == .dorf)
    }

    @Test("Verliebte zeigen sich die Karten standardmäßig nicht (Anleitung), per Hausregel schon") func t05() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.cupid, "Ben", "Cleo")
        #expect(s.prompt.read.contains("Karten behaltet ihr für euch"))
        #expect(!s.prompt.read.contains("zeigt euch gegenseitig"))
        var t = try Play(deck, Settings(loversShowCards: true))
        try t.next(.nightStart)
        try t.pick(.cupid, "Ben", "Cleo")
        #expect(t.prompt.read.contains("zeigt euch gegenseitig eure Karten"))
    }

    @Test("gemischtes Liebespaar gewinnt, wenn nur die beiden übrig sind") func t06() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.cupid, "Ben", "Cleo")
        try s.next(.lovers)
        try s.pick(.wolves, "Dana")
        try s.next(.dawn)
        try s.pick(.captainElection, "Emil")
        try s.pick(.vote, "Anna")
        try s.next(.announce)
        #expect(s.phase == .night)
        try s.next(.nightStart)
        try s.pick(.wolves, "Emil")
        try s.next(.dawn)
        // Spiel ist entschieden → kein Nachfolger mehr nötig
        #expect(s.phase == .over)
        #expect(s.winner == .liebespaar)
    }

    @Test("Dorfbewohner-Paar ist kein eigenes Team") func t07() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.cupid, "Cleo", "Dana")
        try s.next(.lovers)
        try s.kill("Anna")
        try s.kill("Emil")
        try s.kill("Ben")
        #expect(s.winner == .dorf)
    }
}

@Suite("Hexe") struct WitchTests {
    // Anna Hexe, Ben Werwolf, Cleo, Dana, Emil Dorf
    let deck: [RoleId] = [.hexe, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner]

    @Test("rettet und vergiftet in derselben Nacht") func t08() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.wolves, "Cleo")
        #expect(s.kind == .witchHeal)
        #expect(s.prompt.big?.label.contains("Cleo") == true)
        try s.option(.witchHeal, "heal")
        try s.pick(.witchPoison, "Dana")
        #expect(s.kind == .dawn)
        #expect(s.prompt.read.hasPrefix("Hexe, schließe deine Augen."))
        #expect(try s.alive("Cleo"))
        #expect(try !s.alive("Dana"))
        #expect(!s.potions.heal && !s.potions.poison)
        // nächste Nacht: keine Tränke mehr → Hexe wird nicht geweckt
        try s.next(.dawn)
        try s.pick(.captainElection, "Emil")
        try s.pick(.vote)
        try s.next(.announce)
        try s.next(.nightStart)
        try s.pick(.wolves, "Emil")
        #expect(s.kind == .dawn)
    }

    @Test("darf sich mit Hausregel „aus“ nicht selbst retten") func t09() throws {
        var s = try Play(deck, Settings(witchSelfHeal: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        let p = s.prompt
        #expect(p.input == .next)
        #expect(p.hint?.contains("nicht selbst retten") == true)
    }

    @Test("darf sich standardmäßig selbst retten") func t10() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        try s.option(.witchHeal, "heal")
        try s.pick(.witchPoison)
        try s.next(.dawn)
        #expect(try s.alive("Anna"))
    }
}

@Suite("Jäger") struct HunterTests {
    // Anna Jäger, Ben Werwolf, Cleo Werwolf, Dana, Emil, Finn Dorf
    let deck: [RoleId] = [.jaeger, .werwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner]

    @Test("stirbt nachts und schießt am Morgen") func t11() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        try s.next(.dawn)
        #expect(s.kind == .hunter)
        #expect(s.prompt.read.contains("Anna war der Jäger"))
        try s.pick(.hunter, "Ben")
        #expect(s.kind == .announce)
        #expect(try !s.alive("Ben"))
        try s.next(.announce)
        #expect(s.kind == .captainElection)
    }

    @Test("Schuss kann das Spiel beenden") func t12() throws {
        var s = try Play([.jaeger, .werwolf, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        try s.next(.dawn)
        try s.pick(.hunter, "Ben")
        try s.next(.announce)
        #expect(s.winner == .dorf)
    }

    @Test("Jäger als Liebespartner: schießt laut Anleitung nicht, wenn er aus Kummer stirbt") func t13() throws {
        var s = try Play([.jaeger, .werwolf, .amor, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.cupid, "Anna", "Dana")
        try s.next(.lovers)
        try s.pick(.wolves, "Dana")
        try s.next(.dawn)
        #expect(try !s.alive("Anna"))
        #expect(s.kind != .hunter)
    }

    @Test("Hausregel: Jäger schießt bei jedem Tod (hier Liebeskummer)") func t14() throws {
        var s = try Play([.jaeger, .werwolf, .amor, .dorfbewohner, .dorfbewohner, .dorfbewohner], Settings(hunterAlways: true))
        try s.next(.nightStart)
        try s.pick(.cupid, "Anna", "Dana")
        try s.next(.lovers)
        try s.pick(.wolves, "Dana")
        try s.next(.dawn)
        #expect(try !s.alive("Anna"))
        #expect(s.kind == .hunter)
    }
}

@Suite("Hauptmann") struct CaptainTests {
    let deck: [RoleId] = [.werwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner, .dorfbewohner]

    @Test("stirbt und bestimmt einen Nachfolger") func t15() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.wolves, "Cleo")
        try s.next(.dawn)
        try s.pick(.captainElection, "Dana")
        #expect(s.captain == "dana")
        try s.pick(.vote, "Dana")
        try s.next(.announce)
        #expect(s.kind == .successor)
        try s.pick(.successor, "Emil")
        #expect(s.captain == "emil")
        #expect(s.kind == .nightStart)
    }

    @Test("keine Wahl, wenn die Hausregel aus ist") func t16() throws {
        var s = try Play(deck, Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Cleo")
        try s.next(.dawn)
        #expect(s.kind == .vote)
    }
}

@Suite("Spieler entfernen (Admin)") struct RemovingTests {
    @Test("entfernt das Opfer während der Nacht: niemand stirbt") func t17() throws {
        var s = try Play([.werwolf, .hexe, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.wolves, "Cleo")
        #expect(s.kind == .witchHeal)
        try s.remove("Cleo")
        #expect(s.prompt.read.contains("kein Opfer"))
        try s.next(.witchHeal)
        try s.pick(.witchPoison)
        #expect(s.kind == .dawn)
        #expect(s.current.deaths == [])
        #expect(s.prompt.read.contains("niemand gestorben"))
    }

    @Test("ohne Rolleneffekte: kein Jägerschuss, Liebespartner lebt weiter") func t18() throws {
        var s = try Play([.amor, .werwolf, .jaeger, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.cupid, "Cleo", "Dana")
        try s.next(.lovers)
        #expect(s.kind == .wolves)
        try s.remove("Cleo")
        #expect(try s.alive("Dana"))
        #expect(s.lovers == nil)
        #expect(s.kind == .wolves)
        #expect(!s.queued.contains(.hunter))
    }

    @Test("entfernt den Werwolf, der gerade dran ist → Siegprüfung") func t19() throws {
        var s = try Play([.werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        #expect(s.kind == .wolves)
        try s.remove("Anna")
        #expect(s.phase == .over)
        #expect(s.winner == .dorf)
    }

    @Test("Hauptmann entfernt → Erzähler wählt Nachfolger, danach geht es weiter") func t20() throws {
        var s = try Play([.werwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.wolves, "Cleo")
        try s.next(.dawn)
        try s.pick(.captainElection, "Dana")
        #expect(s.kind == .vote)
        try s.remove("Dana")
        #expect(s.kind == .successor)
        #expect(s.prompt.read.contains("verlassen"))
        try s.pick(.successor, "Emil")
        #expect(s.kind == .vote)
        #expect(s.captain == "emil")
    }

    @Test("Jäger wird entfernt, während er schießen soll") func t21() throws {
        var s = try Play([.jaeger, .werwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        try s.next(.dawn)
        #expect(s.kind == .hunter)
        try s.remove("Anna")
        #expect(s.kind == .captainElection)
    }

    @Test("Jäger wird schon bei der Verkündung entfernt: Er schießt nicht mehr") func t47() throws {
        var s = try Play([.jaeger, .werwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        #expect(s.kind == .dawn)
        try s.remove("Anna")
        #expect(s.kind == .dawn)
        try s.next(.dawn)
        #expect(s.kind == .captainElection)
    }

    @Test("Sieg erst nach dem Dieb: entfernen, töten und Rolle ändern beenden das Spiel nicht vorher") func t48() throws {
        // Die Werwölfe liegen als Zusatzkarten in der Mitte
        let deck: [RoleId] = [.dieb, .seherin, .dorfbewohner, .dorfbewohner, .dorfbewohner, .werwolf, .werwolf]
        for atThief in [false, true] {
            for change in 0..<3 {
                var s = try Play(deck, players: 5)
                if atThief { try s.next(.nightStart) }
                switch change {
                case 0: try s.remove("Cleo")
                case 1: try s.kill("Cleo")
                default: s.state = try #require(s.state.changingRole("cleo", to: .hexe))
                }
                #expect(s.phase == .night)
                if !atThief { try s.next(.nightStart) }
                try s.option(.thief, "card0")
                #expect(s.phase == .night)
                #expect(try s.player("anna").role == .werwolf)
            }
            // Geht der Dieb selbst, gibt es wirklich keinen Werwolf mehr
            var s = try Play(deck, players: 5)
            if atThief { try s.next(.nightStart) }
            try s.remove("Anna")
            if !atThief { try s.next(.nightStart) }
            #expect(s.winner == .dorf)
        }
    }

    @Test("Sieg erst nach dem Schuss des Jägers, auch wenn der Erzähler eingreift") func t49() throws {
        var s = try Play([.jaeger, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        try s.remove("Ben")
        #expect(s.kind == .dawn)
        try s.next(.dawn)
        try s.pick(.hunter, "Cleo")
        try s.next(.announce)
        #expect(s.winner == .dorf)
        #expect(try !s.alive("Cleo"))
    }
}

@Suite("Dieb") struct ThiefTests {
    // 4 Spieler + 2 Zusatzkarten: Anna Dieb, Ben Werwolf, Cleo/Dana Dorf, Extra: Seherin, Werwolf
    @Test("nimmt eine Zusatzkarte und spielt sie in derselben Nacht") func t22() throws {
        var s = try Play([.dieb, .werwolf, .dorfbewohner, .dorfbewohner, .seherin, .werwolf], players: 4)
        #expect(s.extraCards == [.seherin, .werwolf])
        try s.next(.nightStart)
        #expect(s.kind == .thief)
        #expect(s.options == ["card0", "card1", "keep"])
        try s.option(.thief, "card0")
        #expect(try s.player("anna").role == .seherin)
        #expect(s.extraCards == [.dieb, .werwolf])
        #expect(s.kind == .seer)
        #expect(s.prompt.read.hasPrefix("Dieb, schließe deine Augen."))
    }

    @Test("muss bei zwei Werwölfen einen nehmen") func t23() throws {
        var s = try Play([.dieb, .seherin, .dorfbewohner, .dorfbewohner, .werwolf, .werwolf], players: 4)
        // kein Werwolf unter den Spielern: Sieg wird erst nach dem Dieb geprüft
        try s.next(.nightStart)
        #expect(s.options == ["card0", "card1"])
        #expect(s.state.submit(.option("keep")) == nil)
        try s.option(.thief, "card1")
        #expect(try s.player("anna").role == .werwolf)
        #expect(try s.state.isWerewolf(s.player("anna")))
    }

    @Test("tauscht nicht und wird Dorfbewohner") func t24() throws {
        var s = try Play([.dieb, .werwolf, .dorfbewohner, .dorfbewohner, .seherin, .jaeger], players: 4)
        try s.next(.nightStart)
        try s.option(.thief, "keep")
        #expect(try s.player("anna").role == .dorfbewohner)
        // Seherin liegt nur als Zusatzkarte im Spiel → wird übersprungen
        #expect(s.kind == .wolves)
    }

    @Test("verlangt Spieler + 2 Karten") func t25() throws {
        #expect(throws: GameError.kartenanzahl(ist: 4, soll: 6)) {
            try Play([.dieb, .werwolf, .dorfbewohner, .dorfbewohner], players: 4)
        }
    }
}

@Suite("Urwolf") struct UrwolfTests {
    // Anna Urwolf, Ben Hexe, Cleo, Dana, Emil Dorf, Finn Seherin
    let deck: [RoleId] = [.urwolf, .hexe, .dorfbewohner, .dorfbewohner, .dorfbewohner, .seherin]

    @Test("infiziert das Opfer: es stirbt nicht und wird Werwolf") func t26() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.pick(.seer, "Cleo")
        try s.next(.seerResult)
        try s.pick(.wolves, "Cleo")
        #expect(s.kind == .urwolf)
        // Urwolf hat den Schlaftext der Werwölfe nicht verbraucht
        #expect(!s.prompt.read.contains("schließt eure Augen"))
        try s.option(.urwolf, "infect")
        #expect(s.kind == .witchHeal)
        #expect(s.prompt.read.hasPrefix("Werwölfe, schließt eure Augen."))
        #expect(s.prompt.read.contains("kein Opfer"))
        try s.next(.witchHeal)
        try s.pick(.witchPoison)
        try s.next(.dawn)
        #expect(try s.alive("Cleo"))
        #expect(try s.state.isWerewolf(s.player("cleo")))
        #expect(s.urwolfUsed)
        // in Nacht 2 nicht mehr verfügbar
        try s.pick(.captainElection, "Dana")
        try s.pick(.vote)
        try s.next(.announce)
        try s.next(.nightStart)
        try s.pick(.seer, "Dana")
        try s.next(.seerResult)
        try s.pick(.wolves, "Dana")
        #expect(s.kind == .witchHeal)
    }

    @Test("Infizierte zählen für den Sieg der Werwölfe") func t27() throws {
        var s = try Play([.urwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        try s.pick(.wolves, "Ben")
        try s.option(.urwolf, "infect")
        try s.next(.dawn)
        try s.pick(.captainElection, "Cleo")
        try s.pick(.vote, "Cleo")
        try s.next(.announce)
        try s.pick(.successor, "Dana")
        #expect(s.winner == nil)
        try s.next(.nightStart)
        #expect(s.kind == .wolves)
        #expect(s.prompt.hint?.contains("Ben (infiziert)") == true)
        try s.pick(.wolves, "Dana")
        try s.next(.dawn)
        #expect(s.winner == .werwolf)
    }
}

@Suite("Weißer Werwolf") struct WhiteWolfTests {
    @Test("tötet in Nacht 2 einen Werwolf und gewinnt allein") func t28() throws {
        // Anna Weißer Werwolf, Ben Werwolf, Cleo, Dana Dorf
        var s = try Play([.weisserwolf, .werwolf, .dorfbewohner, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Cleo")
        try s.next(.dawn)
        try s.pick(.vote, "Dana")
        try s.next(.announce)
        // nur Werwölfe leben, aber der Weiße ist dabei → noch kein Sieg
        #expect(s.winner == nil)
        #expect(s.night == 2)
        try s.next(.nightStart)
        #expect(s.kind == .wolves)
        #expect(s.candidates == ["anna", "ben"])
        try s.pick(.wolves, "Ben")
        #expect(s.kind == .whitewolf)
        try s.pick(.whitewolf, "Ben")
        try s.next(.dawn)
        #expect(s.winner == .weisserwolf)
    }

    @Test("darf niemanden töten") func t29() throws {
        var s = try Play([.weisserwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner, .dorfbewohner])
        try s.switchPhase(toNight: true)
        try s.next(.nightStart)
        try s.pick(.wolves, "Cleo")
        try s.pick(.whitewolf)
        try s.next(.dawn)
        #expect(try s.alive("Ben"))
    }
}

@Suite("Extras") struct ExtrasTests {
    @Test("Die Alte überlebt den ersten Angriff, nicht den zweiten") func t30() throws {
        var s = try Play([.alte, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        #expect(s.kind == .dawn)
        #expect(try s.alive("Anna"))
        #expect(s.alteHit)
        try s.next(.dawn)
        try s.pick(.vote)
        try s.next(.announce)
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        #expect(try !s.alive("Anna"))
    }

    @Test("Die Alte vom Dorf getötet: Dorf verliert die Fähigkeiten") func t31() throws {
        var s = try Play([.alte, .werwolf, .seherin, .dorfbewohner, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.seer, "Ben")
        try s.next(.seerResult)
        try s.pick(.wolves, "Dana")
        try s.next(.dawn)
        try s.pick(.vote, "Anna")
        try s.next(.announce)
        #expect(s.powersLost)
        try s.next(.nightStart)
        #expect(s.kind == .wolves)
    }

    @Test("Dorfdepp wird verschont und verliert das Stimmrecht") func t32() throws {
        var s = try Play([.dorfdepp, .werwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Dana")
        try s.next(.dawn)
        try s.pick(.vote, "Anna")
        #expect(s.kind == .announce)
        #expect(try s.alive("Anna"))
        #expect(try !s.player("anna").canVote)
        #expect(s.current.text?.contains("Dorfdepp") == true)
    }

    @Test("Heiler schützt vor den Werwölfen, nicht zweimal denselben") func t33() throws {
        var s = try Play([.heiler, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.guardian, "Cleo")
        try s.pick(.wolves, "Cleo")
        #expect(try s.alive("Cleo"))
        try s.next(.dawn)
        try s.pick(.vote)
        try s.next(.announce)
        try s.next(.nightStart)
        #expect(s.candidates?.contains("cleo") == false)
    }

    @Test("Ritter: der nächste Werwolf links stirbt in der folgenden Nacht") func t34() throws {
        // Sitzreihenfolge: Anna Ritter, Ben Dorf, Cleo Werwolf, Dana Werwolf, Emil, Finn Dorf
        var s = try Play([.ritter, .dorfbewohner, .werwolf, .werwolf, .dorfbewohner, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        #expect(s.tetanus?.id == "cleo")
        #expect(try s.alive("Cleo"))
        try s.next(.dawn)
        try s.pick(.vote)
        try s.next(.announce)
        try s.next(.nightStart)
        try s.pick(.wolves, "Ben")
        #expect(s.kind == .dawn)
        #expect(try !s.alive("Cleo"))
        #expect(try s.player("cleo").deathCause == .ritter)
    }

    @Test("Fuchs zeigt auf drei Spieler: Werwolf dabei oder Gabe weg") func t35() throws {
        // Anna Fuchs, Ben Dorf, Cleo Dorf, Dana Werwolf, Emil Dorf, Finn Dorf
        var s = try Play([.fuchs, .dorfbewohner, .dorfbewohner, .werwolf, .dorfbewohner, .dorfbewohner])
        try s.next(.nightStart)
        #expect(s.state.submit(.players(["ben"])) == nil)  // zu wenige
        try s.pick(.fox, "Ben", "Dana", "Finn")
        #expect(s.kind == .foxResult)
        #expect(s.current.result == true)
        try s.next(.foxResult)
        try s.switchPhase(toNight: true)
        try s.next(.nightStart)
        try s.pick(.fox, "Ben", "Cleo", "Emil")
        #expect(s.current.result == false)
        #expect(!s.foxActive)
    }

    @Test("Bärenführer: Bär brummt bei Werwolf-Nachbarn (Tote übersprungen)") func t36() throws {
        // Anna Bär, Ben Dorf, Cleo Werwolf, Dana Dorf
        var s = try Play([.baerenfuehrer, .dorfbewohner, .werwolf, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Dana")
        try s.next(.dawn)
        // Nachbarn: Ben und (Dana tot →) Cleo
        #expect(s.kind == .bear)
        #expect(s.current.result == true)
        #expect(s.prompt.read.contains("brummt"))
    }

    @Test("Wildes Kind wird Werwolf, wenn sein Vorbild stirbt") func t37() throws {
        var s = try Play([.wildeskind, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.wildchild, "Cleo")
        try s.pick(.wolves, "Cleo")
        try s.next(.dawn)
        #expect(try s.state.isWerewolf(s.player("anna")))
        #expect(s.wildChildTurned)
    }
}

@Suite("Mehrfach-Rollen") struct MultiplesTests {
    @Test("zwei Seherinnen wachen gemeinsam auf und sehen sich nicht gegenseitig") func t38() throws {
        var s = try Play([.seherin, .seherin, .werwolf, .dorfbewohner, .dorfbewohner])
        #expect(s.queued.filter { $0 == .seer }.count == 1)
        try s.next(.nightStart)
        let p = s.prompt
        #expect(p.hint?.contains("Anna und Ben (gemeinsam)") == true)
        #expect(s.candidates == ["cleo", "dana", "emil"])
    }

    @Test("zwei Hexen teilen sich die Tränke, Selbstrettung gilt für beide") func t39() throws {
        var s = try Play([.hexe, .hexe, .werwolf, .dorfbewohner, .dorfbewohner], Settings(witchSelfHeal: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Ben")
        #expect(s.prompt.input == .next)
        #expect(s.prompt.hint?.contains("nicht selbst retten") == true)
    }

    @Test("jede Alte überlebt ihren eigenen ersten Angriff") func t40() throws {
        var s = try Play([.alte, .alte, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner], Settings(captainElection: false))
        try s.next(.nightStart)
        try s.pick(.wolves, "Anna")
        #expect(try s.alive("Anna"))
        try s.next(.dawn)
        try s.pick(.vote)
        try s.next(.announce)
        try s.next(.nightStart)
        try s.pick(.wolves, "Ben")
        #expect(try s.alive("Ben"))
    }

    @Test("zwei Jäger schießen beide") func t41() throws {
        var s = try Play([.jaeger, .jaeger, .amor, .werwolf, .werwolf, .dorfbewohner, .dorfbewohner], Settings(hunterAlways: true))
        try s.next(.nightStart)
        try s.pick(.cupid, "Anna", "Ben")
        try s.next(.lovers)
        try s.pick(.wolves, "Anna")
        try s.next(.dawn)
        #expect(s.kind == .hunter)
        #expect(s.queue.contains { $0.kind == .hunter && $0.pid == "ben" })
    }
}

@Suite("Admin & Undo") struct AdminUndoTests {
    let deck: [RoleId] = [.werwolf, .werwolf, .dorfbewohner, .dorfbewohner, .dorfbewohner, .jaeger]

    @Test("töten mit Effekten und wiederbeleben") func t42() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        try s.kill("Finn")
        #expect(s.kind == .announce)
        try s.next(.announce)
        try s.pick(.hunter, "Cleo")
        try s.next(.announce)
        #expect(s.kind == .wolves)
        try s.revive("Cleo")
        #expect(try s.alive("Cleo"))
    }

    @Test("Schritt überspringen und Phase wechseln") func t43() throws {
        var s = try Play(deck)
        s.state = try #require(s.state.skippingStep())
        #expect(s.kind == .wolves)
        try s.switchPhase(toNight: false)
        #expect(s.kind == .dawn)
        #expect(s.day == 1)
        try s.switchPhase(toNight: true)
        #expect(s.night == 2)
    }

    @Test("Undo stellt den vorherigen Zustand exakt wieder her") func t44() throws {
        var store = GameStore(try Play(deck).state)
        store.apply { $0.submit(.next) }
        let before = store.state
        store.apply { $0.submit(.players(["cleo"])) }
        #expect(store.state.nightData.wolfTarget == "cleo")
        store.undo()
        #expect(store.state == before)
        #expect(store.state.nightData.wolfTarget == nil)
        store.undo()
        #expect(store.state.current.kind == .nightStart)
        let more = store.undo()
        #expect(!more)
    }

    @Test("Spielstand ist serialisierbar") func t45() throws {
        var s = try Play(deck)
        try s.next(.nightStart)
        let copy = try JSONDecoder().decode(GameState.self, from: JSONEncoder().encode(s.state))
        #expect(copy == s.state)
        #expect(copy.prompt.kind == .wolves)
    }

    @Test("checkWinner: niemand übrig") func t46() throws {
        var s = try Play([.werwolf, .dorfbewohner])
        for i in s.players.indices { s.state.players[i].alive = false }
        #expect(s.state.checkWinner() == .niemand)
    }
}

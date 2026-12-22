import XCTest

/// Spielablauf: jede Szene einmal ansehen, dazu Pause, Hilfe, Erzähler-Menü und Spielende
final class GameTests: SceneTest {
    func testSceneNight1() { scenes("n1-") }
    func testSceneDay1() { scenes("t1-") }
    func testSceneNight2() { scenes("n2-") }

    private func scenes(_ prefix: String) {
        let picks = [
            "n1-cupid": 2, "n1-fox": 3, "n1-witch_poison": 1, "t1-captain_election": 1, "t1-vote": 1,
            "n2-whitewolf": 1, "n2-vote": 1,
        ]
        for name in Self.gameScenes where name.hasPrefix(prefix) {
            launch(name, resume: true)
            XCTAssertTrue(button("Pause").waitForExistence(timeout: 5), name)
            pause(0.7)
            shot(name)
            guard let count = picks[name] else { continue }
            tap("Auswahl treffen")
            pause(0.6)
            shot("\(name)-raster")
            let cells = app.scrollViews.buttons.matching(NSPredicate(format: "enabled == YES AND label != 'Niemand'"))
            for i in 0..<count { cells.element(boundBy: i).tap() }
            pause(0.4)
            shot("\(name)-gewaehlt")
            tap("Weiter")
            pause(0.7)
            shot("\(name)-bestaetigen")
            XCTAssertTrue(button("Bestätigen").exists)
        }
    }

    func testOverlays() {
        launch("n2-dawn", resume: true)
        tap("Pause")
        pause(0.5)
        shot("80-pause")
        tap("Weiterspielen")
        pause(0.5)
        tap("Rollenhilfe")
        pause(0.8)
        shot("81-rollenhilfe")
        tap("Fertig")
        pause(0.8)
        tap("Erzähler-Menü öffnen")
        pause(0.8)
        shot("82-admin")
        tap(button(startingWith: "🌙 Zur"), "Phase wechseln")
        pause(0.5)
        shot("86-dialog-phase")
        tap("Abbrechen")
        pause(0.5)
        app.swipeUp(velocity: .slow)
        pause(0.5)
        shot("83-admin-spieler")
        for _ in 0..<2 { app.swipeUp(velocity: .slow) }
        pause(0.5)
        shot("84-admin-tot")
        let log = button("Verlauf anzeigen")
        scroll(to: log)
        pause(1)
        tap(log, "Verlauf")
        XCTAssertTrue(button("Verlauf ausblenden").waitForExistence(timeout: 5), "Verlauf bleibt zu")
        for _ in 0..<4 { app.swipeUp() }
        shot("85-admin-verlauf")
    }

    /// Messung: Wo kommt der Tipp auf „Verlauf anzeigen“ an?
    func testLogButton() {
        var report: [String] = []
        for round in 1...4 {
            launch("n2-dawn", resume: true)
            tap("Erzähler-Menü öffnen")
            pause(0.8)
            let open = button("Verlauf anzeigen"), close = button("Verlauf ausblenden")
            scroll(to: open)
            pause(1)
            for place in ["Rand", "Rand2", "Ende", "Ende2"] {
                if place == "Ende" { for _ in 0..<3 { app.swipeUp() }; pause(1) }
                let frame = open.frame
                open.tap()
                let opened = close.waitForExistence(timeout: 3)
                report.append("\(round) \(place) y=\(Int(frame.minY))-\(Int(frame.maxY)) von \(Int(app.frame.height)): \(opened)")
                if opened { close.tap(); _ = open.waitForExistence(timeout: 3) }
            }
        }
        print(report.map { "MESSUNG \($0)" }.joined(separator: "\n"))
        XCTAssertFalse(report.contains { $0.hasSuffix("false") }, report.joined(separator: " | "))
    }

    func testEnd() {
        for name in ["ende-dorf", "ende-wolf"] {
            launch(name, resume: true)
            tap("Weiter")
            pause(4)
            shot("90-\(name)")
        }
    }

    /// Zurück nimmt Schritte zurück, der Spielstand übersteht einen Neustart
    func testUndoAndRestart() {
        let folder = UUID().uuidString
        launch("n1-night_start", resume: true, folder: folder)
        tap("Weiter")
        pause(0.5)
        tap("Schritt zurück")
        see("Es wird Nacht im Dorf")
        tap("Weiter")
        pause(0.5)
        let title = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Dieb'")).firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 3))
        app.terminate()
        launch(folder: folder)
        tap("Fortsetzen")
        XCTAssertTrue(title.waitForExistence(timeout: 5))
    }

    func testAbort() {
        launch("n2-dawn", resume: true)
        tap("Erzähler-Menü öffnen")
        pause(0.8)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Runde beenden'")).firstMatch, "Runde beenden")
        pause(0.6)
        tap("Runde beenden")
        XCTAssertTrue(app.textFields["Neuer Spielername"].waitForExistence(timeout: 5))
    }
}

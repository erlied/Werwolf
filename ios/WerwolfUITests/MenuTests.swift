import XCTest

/// Start, Spieler & Rollen, Erweitert, geheime Voreinstellung, Kamera
final class MenuTests: SceneTest {
    private var art: XCUIElement { app.images["Wolf heult vor dem Vollmond im Wald"].firstMatch }

    func testEmpty() {
        launch()
        shot("01-start-leer")
        tap(button(startingWith: "Spieler"), "Spieler")
        see("Neuer Spielername")
        shot("02-setup-leer")
        let field = app.textFields["Neuer Spielername"]
        tap(field, "Namensfeld")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        shot("02-setup-tastatur")
        for name in ["Anna", "Ben"] { field.typeText("\(name)\n") }
        XCTAssertTrue(app.keyboards.firstMatch.exists, "Tastatur bleibt für den nächsten Namen offen")
        shot("02-setup-tippen")
        see("Anna")
        see("Ben")
    }

    func testMenus() {
        launch("voll")
        shot("03-start")
        tap(button(startingWith: "Erweitert"), "Erweitert")
        pause(0.5)
        shot("04-erweitert")
        tap("Zurück")
        tap(button(startingWith: "Spieler"), "Spieler")
        pause(0.5)
        shot("05-setup")
        tap("Lena löschen")
        pause(0.5)
        shot("09-dialog-loeschen")
        tap("Abbrechen")
        pause(0.5)
        XCTAssertTrue(button("Lena löschen").exists)
        tap("Reihenfolge antippen")
        pause(0.8)
        tap("Mia")
        tap("Tim")
        shot("11-reihenfolge")
    }

    func testRoles() {
        launch("voll")
        tap(button(startingWith: "Spieler"), "Spieler")
        pause(0.5)
        app.swipeUp(velocity: .slow)
        pause(0.5)
        shot("06-setup-rollen")
        let info = button("Info zu Dieb")
        scroll(to: info)
        tap(info, "Info")
        pause(0.8)
        shot("08-rolleninfo")
        tap("Fertig")
        pause(0.8)
        for _ in 0..<4 { app.swipeUp() }
        shot("07-setup-ende")
    }

    /// Reihenfolge am Griff ändern
    func testReorder() {
        launch("voll")
        tap(button(startingWith: "Spieler"), "Spieler")
        pause(0.5)
        let grips = app.descendants(matching: .any).matching(NSPredicate(format: "label ENDSWITH 'verschieben'"))
        let before = (0..<3).map { grips.element(boundBy: $0).label }
        grips.element(boundBy: 0).press(
            forDuration: 0.3, thenDragTo: grips.element(boundBy: 2), withVelocity: .slow, thenHoldForDuration: 0.3)
        pause(0.6)
        shot("10-verschoben")
        XCTAssertEqual((0..<3).map { grips.element(boundBy: $0).label }, [before[1], before[2], before[0]])
    }

    func testSecret() {
        launch("voll")
        XCTAssertTrue(art.waitForExistence(timeout: 5))
        let point = art.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let role = button(startingWith: "Voreingestellt")
        for _ in 0..<4 where !role.exists {
            for _ in 0..<3 {
                point.doubleTap()
                pause(0.25)
            }
            _ = role.waitForExistence(timeout: 1.5)
        }
        shot("12-geheim")
        tap(role, "Voreingestellt")
        tap(button(startingWith: "Adham"), "Adham")
        pause(0.5)
        shot("13-geheim-auswahl")
        tap(button(startingWith: "Seherin"), "Seherin")
        pause(0.5)
        shot("14-geheim-gesetzt")
        let code = app.textFields["Code"].firstMatch
        scroll(to: code)
        tap(code, "Code")
        code.typeText("0300")
        tap("OK")
        pause(0.5)
        shot("16-geheim-frei")
    }

    func testPresetDot() {
        launch("preset")
        shot("17-start-punkt")
    }

    /// Statt der Geste; die prüft „zwei Finger, dreimal tippen“ in WerwolfKit
    private func openCamera() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName("werwolf.test.kamera" as CFString), nil, nil, true)
    }

    func testCamera() {
        launch("voll", unlocked: true)
        XCTAssertTrue(button("Spiel starten").waitForExistence(timeout: 10))
        openCamera()
        XCTAssertTrue(button("Vorne").waitForExistence(timeout: 10))
        pause(1)
        shot("18-kamera")
        tap("Vorne")
        pause(0.5)
        tap("Fertig")
        pause(1)
        tap("Spiel starten")
    }

    func testCameraLocked() {
        launch("voll")
        XCTAssertTrue(button("Spiel starten").waitForExistence(timeout: 10))
        openCamera()
        XCTAssertFalse(button("Vorne").waitForExistence(timeout: 4))
    }

    /// Auch über einem Blatt mit offener Rückfrage; danach ist alles wieder bedienbar
    func testCameraAboveDialog() {
        launch("n2-dawn", resume: true, unlocked: true)
        tap("Erzähler-Menü öffnen")
        pause(0.8)
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Runde beenden'")).firstMatch, "Runde beenden")
        XCTAssertTrue(button("Abbrechen").waitForExistence(timeout: 5))
        pause(0.8)
        openCamera()
        XCTAssertTrue(button("Vorne").waitForExistence(timeout: 10), "Kamera-Blatt über der Rückfrage")
        pause(0.8)
        shot("18-kamera-dialog")
        app.buttons.matching(identifier: "Fertig").allElementsBoundByIndex.last { $0.isHittable }?.tap()
        pause(1)
        tap("Abbrechen")
        pause(1)
        tap("Fertig")
        pause(1)
        tap("Pause")
    }

    /// Messung: Auf welcher Ebene öffnet sich das Kamera-Blatt über einer Rückfrage?
    func testCameraLevel() {
        var report: [String] = []
        for round in 1...6 {
            launch("n2-dawn", resume: true, unlocked: true)
            try? FileManager.default.removeItem(atPath: "/tmp/werwolf-kamera.txt")
            tap("Erzähler-Menü öffnen")
            pause(0.8)
            tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Runde beenden'")).firstMatch, "Runde beenden")
            XCTAssertTrue(button("Abbrechen").waitForExistence(timeout: 5))
            pause(0.8)
            openCamera()
            let opened = button("Vorne").waitForExistence(timeout: 6)
            let state = (try? String(contentsOfFile: "/tmp/werwolf-kamera.txt", encoding: .utf8)) ?? "keine Meldung"
            report.append("\(round): \(opened) (\(state))")
        }
        XCTAssertTrue(false, report.joined(separator: " | "))
    }
}

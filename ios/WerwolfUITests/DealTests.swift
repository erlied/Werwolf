import XCTest

/// Karten verteilen und fortsetzen
final class DealTests: SceneTest {
    func testDeal() {
        launch("deal")
        shot("19-fortsetzen")
        tap("Verwerfen")
        pause(0.5)
        shot("20-dialog-verwerfen")
        tap("Abbrechen")
        pause(0.5)
        tap("Fortsetzen")
        pause(0.8)
        shot("21-karte")
        XCTAssertFalse(button("Weitergeben").isEnabled, "erst nach dem Ansehen weitergeben")
        card.tap()
        pause(0.8)
        shot("22-karte-oben")
        tap("Weitergeben")
        pause(0.12)
        shot("22-karte-wechsel")
        pause(0.8)
        while button("Weitergeben").exists {
            card.tap()
            pause(0.3)
            button("Weitergeben").tap()
            pause(0.5)
        }
        card.tap()
        tap("Fertig")
        pause(0.6)
        shot("23-bereit")
    }

    /// Ziehen zeigt die Rolle, Loslassen deckt sie zu, Schnippen lässt die Karte oben
    func testDrag() {
        launch("deal", resume: true)
        pause(0.5)
        let start = card.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
        let resting = card.frame.minY
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -60)), withVelocity: .slow,
            thenHoldForDuration: 0.4)
        pause(0.6)
        XCTAssertEqual(card.frame.minY, resting, accuracy: 3)
        XCTAssertFalse(button("Weitergeben").isEnabled, "zu wenig angehoben")
        start.press(
            forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -260)), withVelocity: .slow,
            thenHoldForDuration: 0.4)
        pause(0.6)
        XCTAssertEqual(card.frame.minY, resting, accuracy: 3)
        XCTAssertTrue(button("Weitergeben").isEnabled, "Rolle war zu sehen")
        card.swipeUp(velocity: .fast)
        pause(0.8)
        shot("22-geschnippt")
        XCTAssertLessThan(card.frame.minY, resting - 100)
    }

    private var card: XCUIElement { button(startingWith: "Karte von") }
}

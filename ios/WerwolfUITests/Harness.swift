import XCTest

/// Startet die App in einer vorbereiteten Szene und legt Bilder für den Vergleich mit den Referenzbildern ab
@MainActor
class SceneTest: XCTestCase {
    let app = XCUIApplication()

    private static let scenes: [String: Any] = {
        guard let url = Bundle(for: SceneTest.self).url(forResource: "scenes", withExtension: "json"),
            let data = try? Data(contentsOf: url),
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return json
    }()

    static var gameScenes: [String] { scenes.keys.filter { $0.contains("-") && !$0.hasPrefix("ende") }.sorted() }

    override func setUp() async throws {
        continueAfterFailure = false
    }

    /// `folder`: gleicher Name = gleiche gespeicherte Daten wie beim vorigen Start
    func launch(_ scene: String? = nil, resume: Bool = false, unlocked: Bool = false, folder: String? = nil) {
        app.launchEnvironment = [
            "WERWOLF_TEST": folder ?? UUID().uuidString, "WERWOLF_STILL": "1", "WERWOLF_RESUME": resume ? "1" : "0",
        ]
        app.launchArguments = ["-werwolf.unlocked", unlocked ? "YES" : "NO"]
        if let scene, let data = Self.scenes[scene] as? [String: Any] {
            for (key, name) in [("roster", "WERWOLF_ROSTER"), ("session", "WERWOLF_SESSION")] {
                guard let value = data[key], let json = try? JSONSerialization.data(withJSONObject: value) else {
                    continue
                }
                app.launchEnvironment[name] = String(decoding: json, as: UTF8.self)
            }
        }
        app.launch()
    }

    func shot(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        XCTAssertNoThrow(try png.write(to: URL(filePath: folder).appending(path: "\(name).png")))
    }

    func button(_ label: String) -> XCUIElement {
        app.buttons[label].firstMatch
    }

    func button(startingWith label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) {
        tap(button(label), label, file: file, line: line)
    }

    func tap(_ element: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "„\(name)“ fehlt", file: file, line: line)
        element.tap()
    }

    func see(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let match = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5), "„\(text)“ nicht zu sehen", file: file, line: line)
    }

    /// Nach oben wischen, bis das Element wirklich zu sehen ist. Der gemeldete Rahmen zählt bei Glasknöpfen
    /// 40 pt Schatten mit; „antippbar“ heißt deshalb noch nicht, dass der Knopf schon im Bild ist.
    func scroll(to element: XCUIElement) {
        for _ in 0..<12 where !(element.exists && element.isHittable && element.frame.midY < app.frame.maxY - 34) {
            app.swipeUp(velocity: .slow)
        }
    }

    func pause(_ seconds: Double) {
        Thread.sleep(forTimeInterval: seconds)
    }
}

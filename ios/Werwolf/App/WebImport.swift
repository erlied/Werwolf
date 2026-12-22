import Foundation
import WebKit
import WerwolfKit

/// Übernimmt beim ersten Start Spielerliste, Einstellungen und Spielstand aus der früheren
/// Web-Fassung der App. Deren Daten liegen im Speicher von WebKit und lassen sich nur mit einer
/// (unsichtbaren) Webseite unter der alten Adresse lesen. Kamera-Einstellungen und Freischaltung
/// stehen schon in UserDefaults und bleiben ohne Zutun erhalten.
@MainActor
enum WebImport {
    private static let script = """
        JSON.stringify({
          roster: localStorage.getItem('werwolf.roster.v1'),
          session: localStorage.getItem('werwolf.session.v1')
        })
        """

    private struct OldData: Decodable {
        let roster, session: String?
    }

    static func run(into model: AppModel) async {
        let untouched = model.roster
        var old: OldData?
        if hasWebData {
            old = await read()
            // Nicht lesbar: nichts speichern, dann versucht es der nächste Start noch einmal
            if old == nil { return }
        }
        // Hat inzwischen schon jemand etwas eingegeben, bleibt das stehen
        guard model.roster == untouched, model.session == nil else { return }
        model.adopt(
            roster: old?.roster.flatMap { Storage.decodeRoster(Data($0.utf8)) },
            session: old?.session.flatMap { Storage.decodeSession(Data($0.utf8)) })
    }

    /// Bei einer neuen Installation gibt es nichts zu holen
    private static var hasWebData: Bool {
        FileManager.default.fileExists(atPath: URL.libraryDirectory.appending(path: "WebKit").path)
    }

    private static func read() async -> OldData? {
        let configuration = WKWebViewConfiguration()
        configuration.setURLSchemeHandler(EmptyPage(), forURLScheme: "capacitor")
        let view = WKWebView(frame: .zero, configuration: configuration)
        guard let url = URL(string: "capacitor://localhost/") else { return nil }
        view.load(URLRequest(url: url))
        for _ in 0..<100 where view.isLoading || view.url == nil {
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard let json = try? await view.evaluateJavaScript(script) as? String else { return nil }
        return try? JSONDecoder().decode(OldData.self, from: Data(json.utf8))
    }
}

/// Liefert unter der alten Adresse eine leere Seite
private final class EmptyPage: NSObject, WKURLSchemeHandler {
    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        let page = Data("<!doctype html><title>.</title>".utf8)
        task.didReceive(
            URLResponse(url: url, mimeType: "text/html", expectedContentLength: page.count, textEncodingName: "utf-8"))
        task.didReceive(page)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {}
}

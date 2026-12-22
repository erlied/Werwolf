import AppIntents

// Kurzbefehl für die Action-Taste

/// „Aufnahme“: startet oder stoppt die Videoaufnahme. In den iPhone-Einstellungen unter
/// Action-Taste → Kurzbefehl → Werwölfe → Aufnahme auswählbar.
struct ToggleRecordingIntent: AppIntent {
    static let title: LocalizedStringResource = "Aufnahme starten/stoppen"
    static let description = IntentDescription("Startet oder stoppt die Videoaufnahme der Werwolf-Runde.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        VideoRecorder.shared.toggleWhenActive()
        return .result()
    }
}

struct WerwolfShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ToggleRecordingIntent(),
            phrases: [
                "Aufnahme in \(.applicationName)",
                "\(.applicationName) Aufnahme",
            ],
            shortTitle: "Aufnahme",
            systemImageName: "record.circle"
        )
    }
}

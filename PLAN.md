# Plan: Erzähler-Hilfe „Werwölfe“

Alle genannten Dateien liegen in `ios/WerwolfKit/Sources/WerwolfKit/`.

## 1. Rollen-Datenmodell (`Roles.swift`)

Jede Rolle ist ein reines Datenobjekt:

```swift
struct RoleDef {
  let id: RoleId           // .seherin, .werwolf, …
  let name: String         // „Seherin“
  let emoji: String        // 🔮
  let team: Team           // .dorf, .werwolf, .solo
  let short: String        // eine Zeile für die Karte beim Verteilen
  let description: String  // ausführliche Regel (ⓘ-Info)
  let expansion: Bool      // Grundspiel oder Extra
  let single: Bool         // nur einmal pro Spiel erlaubt
  let night: NightDef?     // nur Rollen mit eigener Nachtphase
}

struct NightDef {
  let order: Int           // Position in der Nacht (kleiner = früher)
  let when: NightWhen      // .first, .every, .even (nur Nacht 1, jede, jede 2.)
  let wake: String         // Vorlesetext zum Aufwecken + Aufgabe
  let sleep: String        // Vorlesetext zum Einschlafen
}
```

Die Engine liest Reihenfolge, Texte und Teams aus diesen Daten. Für die
Wirkung einer Aktion gibt es pro Rolle einen Handler in der Engine.
Neue Rolle = Eintrag in `Roles.swift` (+ ggf. Handler).

Der **Hauptmann** ist keine Karte, sondern ein Titel (Wahl am 1. Tag).

## 2. Nachtreihenfolge

| # | Rolle | Wann |
|---|-------|------|
| 10 | Dieb | nur Nacht 1 |
| 20 | Amor | nur Nacht 1 |
| 25 | Verliebte erkennen sich | nur Nacht 1 |
| 30 | Wildes Kind (Vorbild wählen) | nur Nacht 1 |
| 40 | Seherin | jede Nacht |
| 50 | Fuchs | jede Nacht (solange er seine Gabe hat) |
| 60 | Heiler / Leibwächter | jede Nacht |
| 70 | Werwölfe (+ kleines Mädchen darf blinzeln) | jede Nacht |
| 75 | Urwolf (Infektion, 1× pro Spiel) | jede Nacht |
| 80 | Weißer Werwolf | jede 2. Nacht (2, 4, 6 …) |
| 90 | Hexe (Heiltrank, dann Gifttrank) | jede Nacht |

Morgens: Tote verkünden → Jäger schießt → Hauptmann-Nachfolge →
Bärenführer (brummt der Bär?) → Siegprüfung → (Tag 1: Hauptmann-Wahl) →
Abstimmung → Folgen → Siegprüfung → Nacht.

## 3. Zustandsmaschine (`Engine.swift`)

* `GameState` ist ein reines, serialisierbares Objekt (Spieler, Nacht-Daten,
  Tränke, Liebespaar, Hauptmann, Warteschlange von Schritten, Log).
* Eine Phase (Nacht/Tag) wird als **Warteschlange von Schritten** angelegt.
  Jeder Schritt prüft beim Aktivieren, ob er gilt (Rolle lebt, Gabe noch da …),
  sonst wird er übersprungen.
* `GameState.prompt` (`Prompt.swift`) erzeugt aus dem aktuellen Schritt, was die UI zeigt:
  Vorlesetext, Erzähler-Hinweis und Eingabe (Spieler-Raster, Optionen, nur Weiter).
* `submit(_:)` wendet die Eingabe an und rückt vor; `nil` heißt, sie passt nicht.
* Todesfälle laufen über `kill()`: Liebeskummer, Jäger, Hauptmann-Nachfolge,
  Wildes Kind, Die Alte, Ritter. Folgeschritte (Jägerschuss, Nachfolger,
  Verkündung) werden **vorne** in die Warteschlange gestellt.
* Siegprüfung erst, wenn keine dringenden Folgeschritte mehr offen sind.
* Admin-Aktionen (entfernen, töten, wiederbeleben, Rolle ändern, Schritt
  überspringen, Phase wechseln) stehen in `Admin.swift`, ebenfalls als reine Funktionen.
  Sie beenden das Spiel nicht, solange Dieb oder Jäger noch an der Reihe sind.
* Undo: Der `GameStore` hält eine Liste früherer Zustände (Snapshots).
* Keine UI-Abhängigkeit, alles mit Swift Testing getestet; Vergleichsspiele aus der ursprünglichen
  TypeScript-Fassung liegen in den Test-Fixtures.

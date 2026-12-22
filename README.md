# Werwölfe – Erzähler-Hilfe

Kostenlose iPhone-App für den Erzähler beim Partyspiel „Die Werwölfe von Düsterwald“.
Ein Handy, eine Person erzählt: Die App verteilt die Rollen, sagt dir Schritt für Schritt, was du
vorlesen sollst, und rechnet alles aus (Nachtopfer, Hexentränke, Liebespaar, Jäger, Hauptmann,
Sieg). Funktioniert komplett offline. Kein Konto, kein Tracking. Nativ in Swift und SwiftUI, ab iOS 17.

![Screenshots](docs/screenshots.jpg)

## Funktionen

* Spielerliste bleibt gespeichert (Namen, Sitzreihenfolge, letzte Rollenauswahl).
  Schalter „spielt mit / setzt aus“ pro Person.
* Rollen: Dorfbewohner, Werwolf, Seherin, Hexe, Jäger, Amor, Kleines Mädchen, Dieb, Hauptmann
  sowie Fuchs, Weißer Werwolf, Urwolf, Dorfdepp, Die Alte, Heiler, Ritter mit dem rostigen
  Schwert, Bärenführer, Wildes Kind.
* Karten verteilen: Karte nach oben ziehen, Rolle ansehen, weitergeben.
* Erzähler-Menü (Schild oben rechts): Spieler entfernen (ohne Rolleneffekte), töten,
  wiederbeleben, Rolle ändern, Schritt zurück, Schritt überspringen, Nacht/Tag wechseln.
* Spielstand wird bei jeder Änderung gespeichert – beim nächsten Start lässt sich das Spiel fortsetzen.
* Hausregeln: Rollen der Toten aufdecken, Hexe darf sich selbst retten, Hauptmann-Wahl,
  Verliebte zeigen sich die Karten.
* Videoaufnahme der Runde, während man die App bedient (siehe unten).

## Installieren

Jeder Push auf `main` baut über `.github/workflows/ios.yml` eine unsignierte `Werwolf.ipa` und hängt
sie an ein [GitHub-Release](../../releases/latest). Signieren z. B. mit KSign auf dem iPhone. Updates
über die vorhandene App installieren, dann bleiben Namen und Spielstand erhalten.

## Videoaufnahme

* Start und Stopp mit der Action-Taste: iPhone-Einstellungen → Action-Taste → „Kurzbefehl“ → App
  „Werwölfe“ → „Aufnahme“. 1× Vibration = läuft, 2× = gestoppt, 3× = Fehler oder kein Zugriff.
* Einstellungen (Kamera vorne, hinten oder beide, Qualität bis 4K/120): mit zwei Fingern dreimal
  tippen, sobald die Kamera im Geheimmenü freigeschaltet ist.
* Während der Aufnahme mit der hinteren Kamera: Leiser-Taste = 0,5×, Lauter-Taste = 1×.
* Videos landen automatisch in Fotos, alle 10 Minuten als neue Datei. Klappt das nicht, bleiben sie in
  der App und werden beim nächsten Start erneut übernommen. Verlässt man die App, wird gespeichert und
  die Aufnahme endet.

## Entwicklung

Gebaut wird mit Xcode 16.4 (`ios/Werwolf.xcodeproj`, Schema `App`). Die Spiellogik läuft ohne
Oberfläche und testet sich auch unter Linux:

```bash
swift test --package-path ios/WerwolfKit
```

* `ios/WerwolfKit/` – Spiellogik, Einstellungen und Speicher als eigenes Paket, ohne UI-Code.
  * `Roles.swift` – alle Rollen als Daten (Name, Emoji, Team, Texte, Nachtreihenfolge). Neue Rolle:
    hier eintragen, bei besonderer Wirkung zusätzlich in `Engine.swift` behandeln.
  * `Engine.swift`, `Prompt.swift`, `Admin.swift` – Ablauf, Texte je Schritt, Eingriffe des Erzählers.
* `ios/Werwolf/` – Oberfläche (SwiftUI) und Kamera (AVFoundation). Bilder liegen in
  `Assets.xcassets/Icons` (Name = Rollen-ID).
* `ios/WerwolfUITests/` – Bedientests im Simulator mit Bildern der Oberfläche.
* `.github/workflows/native.yml` prüft jeden Push auf einen Branch `claude/…`.
* `PLAN.md` – Datenmodell, Nachtreihenfolge, Aufbau der Zustandsmaschine.

# Werwölfe – Erzähler-Hilfe

Kostenlose Web-App (PWA) für den Erzähler beim Partyspiel „Die Werwölfe von Düsterwald“.
Ein Handy, eine Person erzählt: Die App verteilt die Rollen, sagt dir Schritt für Schritt, was du
vorlesen sollst, und rechnet alles aus (Nachtopfer, Hexentränke, Liebespaar, Jäger, Hauptmann,
Sieg). Funktioniert nach dem ersten Laden komplett offline. Kein Konto, kein Tracking.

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
* Spielstand wird bei jeder Änderung gespeichert – nach dem Neuladen „Spiel fortsetzen?“.
* Hausregeln: Rollen der Toten aufdecken, Hexe darf sich selbst retten, Hauptmann-Wahl,
  Verliebte zeigen sich die Karten.
* Bild-Icons liegen in `src/assets/icons/` (Dateiname = Rollen-ID). Fehlt eins, wird das Emoji gezeigt.

## Entwicklung

```bash
npm install
npm run dev        # Entwicklungsserver
npm test           # Tests der Spiellogik (Vitest)
npm run build      # Produktions-Build nach dist/
npm run e2e        # komplettes 8-Spieler-Spiel per Playwright (vorher: npx vite preview)
```

* `src/game/roles.ts` – alle Rollen als Daten (Name, Emoji, Team, Texte, Nachtreihenfolge).
  Neue Rolle: hier eintragen, bei besonderer Wirkung zusätzlich einen Handler in `engine.ts`.
* `src/game/engine.ts` – reine Zustandsmaschine ohne UI-Code.
* `src/screens/`, `src/components/` – Oberfläche (React).
* `PLAN.md` – Datenmodell, Nachtreihenfolge, Aufbau der Zustandsmaschine.

## Veröffentlichung

Bei jedem Push auf `main` baut `.github/workflows/deploy.yml` die App und stellt sie auf
GitHub Pages unter `https://<name>.github.io/<Repo>/` bereit.

import SwiftUI
import WerwolfKit

/// Erzähler-Menü: eingreifen, nachsehen, korrigieren
struct AdminPanel: View {
    /// Runde soll nach dem Schließen des Blatts beendet werden
    @Binding var abort: Bool

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var dialog: Dialog?
    @State private var showLog = false

    var body: some View {
        SheetView(title: "Erzähler-Menü", full: true) {
            if let store = model.session?.store {
                controls(store)
                status(store.state)
                overview(store.state)
                SectionTitle("Spieler bearbeiten")
                VStack(spacing: 8) {
                    ForEach(store.state.players) { p in
                        AdminPlayer(state: store.state, player: p, dialog: $dialog)
                    }
                }
                log(store.state)
            }
        }
        .dialog($dialog)
    }

    private func controls(_ store: GameStore) -> some View {
        let over = store.state.phase == .over
        let toNight = store.state.phase != .night
        return VStack(spacing: 0) {
            SectionTitle("Spielsteuerung", top: 8)
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                GridRow {
                    Button("↩\u{FE0E} Schritt zurück") { model.undo() }.disabled(store.past.isEmpty)
                    Button("⏭\u{FE0E} Überspringen") { model.perform { $0.skippingStep() } }.disabled(over)
                }
                GridRow {
                    Button(toNight ? "🌙 Zur Nacht" : "☀️ Zum Tag") {
                        dialog = Dialog(
                            title: toNight ? "Zur Nacht wechseln?" : "Zum Tag wechseln?",
                            text: toNight
                                ? "Der Rest des Tages wird übersprungen und eine neue Nacht beginnt."
                                : "Der Rest der Nacht wird übersprungen. Bisherige Nacht-Aktionen werden ausgewertet.",
                            confirm: "Wechseln"
                        ) {
                            model.perform { $0.switchingPhase(toNight: toNight) }
                            dismiss()
                        }
                    }
                    Button("✖\u{FE0E} Runde beenden") {
                        dialog = Dialog(
                            title: "Runde beenden?",
                            text:
                                "Der Spielstand wird gelöscht und kann nicht wiederhergestellt werden. Die Spielerliste bleibt erhalten.",
                            confirm: "Runde beenden"
                        ) {
                            abort = true
                            dismiss()
                        }
                    }
                }
            }
            .buttonStyle(.admin(minHeight: 52))
        }
    }

    @ViewBuilder private func status(_ s: GameState) -> some View {
        let lines = statusLines(s)
        if !lines.isEmpty {
            SectionTitle("Status")
            LogBox(text: lines.joined(separator: "\n"), size: 15)
        }
    }

    private func statusLines(_ s: GameState) -> [String] {
        func has(_ role: RoleId) -> Bool { s.players.contains { $0.role == role } }
        var lines: [String] = []
        if has(.hexe) {
            lines.append(
                "🧪 Hexe: Heiltrank \(s.potions.heal ? "da" : "weg"), Gifttrank \(s.potions.poison ? "da" : "weg")")
        }
        if let l = s.lovers { lines.append("❤️ Liebespaar: \(l.map(s.nameOf).joined(separator: " & "))") }
        if let c = s.captain { lines.append("🎖️ Hauptmann: \(s.nameOf(c))") }
        if has(.urwolf) { lines.append("🐺 Urwolf: Infektion \(s.urwolfUsed ? "benutzt" : "noch frei")") }
        if has(.fuchs) { lines.append("🦊 Fuchs: \(s.foxActive ? "hat seine Gabe" : "Gabe verloren")") }
        if let m = s.wildChildModel {
            lines.append("🧒 Vorbild: \(s.nameOf(m))\(s.wildChildTurned ? " (tot – Kind ist Werwolf)" : "")")
        }
        if s.powersLost { lines.append("👵 Die Alte ist tot: Dorf-Fähigkeiten weg") }
        if let t = s.tetanus { lines.append("⚔️ \(s.nameOf(t.id)) stirbt am rostigen Schwert") }
        return lines
    }

    private func overview(_ s: GameState) -> some View {
        VStack(spacing: 0) {
            SectionTitle("Alle Rollen auf einen Blick")
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8
            ) {
                ForEach(s.players) { p in
                    HStack(spacing: 8) {
                        Icon(name: p.removed ? "tuer" : p.role.rawValue, emoji: p.role.def.emoji, size: 30)
                        Text(p.name).strikethrough(!p.alive).lineLimit(1).leading()
                    }
                    .font(.nunito(.black, TextSize.sub))
                    .padding(.horizontal, 13)
                    .padding(.vertical, 5)
                    .frame(minHeight: 44)
                    .glass(radius: 12)
                    .opacity(p.alive ? 1 : 0.5)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(p.name): \(p.role.def.name)")
                }
            }
        }
    }

    @ViewBuilder private func log(_ s: GameState) -> some View {
        SectionTitle("Verlauf")
        Button(showLog ? "Verlauf ausblenden" : "Verlauf anzeigen") { showLog.toggle() }
            .buttonStyle(.ghost(block: true))
        if showLog { LogBox(text: s.log.joined(separator: "\n"), size: TextSize.caption).padding(.top, 8) }
    }
}

/// Dunkler Kasten für Listen und Protokolle, Text lässt sich kopieren
struct LogBox: View {
    let text: String
    var size: CGFloat

    var body: some View {
        Text(text)
            .font(.nunito(.bold, size))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
            .multilineTextAlignment(.leading)
            .leading()
            .padding(12)
            .background(.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 12, style: .circular))
            .opacity(0.85)
    }
}

/// Eine Person im Erzähler-Menü: Rolle ändern, töten, wiederbeleben, entfernen
private struct AdminPlayer: View {
    let state: GameState
    let player: Player
    @Binding var dialog: Dialog?

    @Environment(AppModel.self) private var model

    var body: some View {
        let p = player
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Icon.row(p.alive ? p.role.rawValue : "grab", emoji: p.role.def.emoji)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 2) {
                        Text(p.name + " ")
                        Group {
                            if state.captain == p.id { Text("🎖️").accessibilityLabel("Hauptmann") }
                            if state.lovers?.contains(p.id) == true { Text("❤️").accessibilityLabel("verliebt") }
                            if p.infected { Text("🧪").accessibilityLabel("infiziert") }
                            if !p.canVote { Text("🚫").accessibilityLabel("darf nicht abstimmen") }
                        }
                        .font(.system(size: 15))
                    }
                    .font(.nunito(.black, TextSize.body))
                    Text(details)
                        .font(.nunito(.extraBold, TextSize.caption))
                        .opacity(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .leading()
            }
            .accessibilityElement(children: .combine)
            if !p.removed {
                roleMenu
                HStack(spacing: 8) {
                    if p.alive {
                        button("Töten", icon: "grab", emoji: "💀") {
                            ask(
                                "\(p.name) töten?",
                                "Mit allen Folgen: Liebespartner stirbt mit, Jäger schießt, Hauptmann bestimmt Nachfolger.",
                                "Töten"
                            ) { $0.killingPlayer(p.id) }
                        }
                        .disabled(state.phase == .over)
                    } else {
                        button("Wiederbeleben", icon: "wiederbeleben", emoji: "✨") {
                            model.perform { $0.revivingPlayer(p.id) }
                        }
                    }
                    button("Entfernen", icon: "tuer", emoji: "🚪") {
                        ask(
                            "\(p.name) aus der Runde entfernen?",
                            "Für alle, die nach Hause müssen: Die Person ist einfach weg – ohne Rolleneffekte und ohne Verkündung. In der gespeicherten Spielerliste bleibt der Name stehen.",
                            "Entfernen"
                        ) { $0.removingPlayer(p.id) }
                    }
                }
            }
        }
        .padding(13)
        .glass(radius: 16)
        .opacity(p.removed ? 0.5 : p.alive ? 1 : 0.75)
    }

    private var details: String {
        let p = player
        let role = p.role.def
        var text = "\(role.emoji) \(role.name)"
        if p.startRole != p.role { text += " (vorher \(p.startRole.def.name))" }
        if state.isWerewolf(p) && role.team != .werwolf && p.role != .weisserwolf { text += " · zählt als Werwolf" }
        let condition =
            p.removed ? "hat die Runde verlassen" : p.alive ? "lebt" : "tot – \(p.deathCause?.label ?? "")"
        return text + " · " + condition
    }

    private var roleMenu: some View {
        let p = player
        return Menu {
            Picker(
                "Rolle",
                selection: Binding(
                    get: { p.role },
                    set: { role in if role != p.role { model.perform { $0.changingRole(p.id, to: role) } } })
            ) {
                ForEach(RoleDef.all, id: \.id) { Text("\($0.emoji) \($0.name)").tag($0.id) }
            }
        } label: {
            HStack {
                Text("\(p.role.def.emoji) \(p.role.def.name)").leading()
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 13, weight: .bold)).opacity(0.7)
            }
            .font(.nunito(.extraBold, TextSize.body))
            .foregroundStyle(.white)
            .padding(.horizontal, 13)
            .frame(minHeight: 44)
            .glass(radius: 12)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("Rolle von \(p.name) ändern")
        .accessibilityValue(p.role.def.name)
    }

    private func button(_ label: String, icon: String, emoji: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Icon(name: icon, emoji: emoji, size: 26)
                Text(label).lineLimit(1).minimumScaleFactor(0.7)
            }
        }
        .buttonStyle(.admin(minHeight: 44))
    }

    private func ask(
        _ title: String, _ text: String, _ confirm: String, _ change: @escaping (GameState) -> GameState?
    ) {
        dialog = Dialog(title: title, text: text, confirm: confirm) { model.perform(change) }
    }
}

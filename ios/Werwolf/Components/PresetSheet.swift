import SwiftUI
import WerwolfKit

/// Geheimes Menü: Rollen für einzelne Personen voreinstellen (nur nächste Runde)
struct PresetSheet: View {
    @Environment(AppModel.self) private var model
    @State private var picking: RosterPlayer?

    var body: some View {
        SheetView(title: picking.map { "Rolle für \($0.name)" } ?? "Voreinstellung", full: true, centered: true) {
            if let picking { rolePicker(picking) } else { list }
        }
    }

    @ViewBuilder private var list: some View {
        let active = model.roster.preset.active
        let valid = model.roster.validPreset
        let players = model.roster.activePlayers
        Segmented(
            label: "Rollenverteilung",
            items: [
                .init(value: false, label: "Zufall", icon: "wuerfel"),
                .init(value: true, label: "Voreingestellt", icon: "schluessel"),
            ],
            selection: active
        ) { model.roster.preset.active = $0 }
        .padding(.top, 8)
        Hint(
            active
                ? "Gilt nur für die nächste Runde. Danach steht es automatisch wieder auf Zufall."
                : "Aus: Alle Rollen werden zufällig verteilt. Deine Zuteilung bleibt gespeichert.")

        SectionTitle("Personen (\(players.count))")
        Panel {
            if players.isEmpty {
                Text("Noch keine Spieler.")
                    .font(.nunito(.extraBold, TextSize.body))
                    .leading()
                    .padding(.horizontal, 16)
                    .frame(minHeight: 56)
            }
            ForEach(players) { p in
                if p.id != players.first?.id { Line() }
                let role = valid[p.id]
                MenuRow(icon: role?.rawValue ?? "wuerfel", label: p.name, value: role?.def.name ?? "Zufall") {
                    picking = p
                }
            }
        }
        .opacity(active ? 1 : 0.55)
        Hint("Wählbar sind nur Rollen, die in „Spieler & Rollen“ aktiv und noch frei sind.")
        CodeSection()
    }

    @ViewBuilder private func rolePicker(_ player: RosterPlayer) -> some View {
        let current = model.roster.validPreset[player.id]
        LazyVGrid(columns: grid(minimum: 96), spacing: 8) {
            PickTile(label: "Zufall", icon: "wuerfel", isOn: current == nil) { assign(player, nil) }
            ForEach(model.roster.freeRoles(for: player.id), id: \.self) { role in
                PickTile(label: role.def.name, icon: role.rawValue, isOn: current == role) { assign(player, role) }
            }
        }
        .padding(.top, 8)
        Button("Zurück zur Liste") { picking = nil }
            .buttonStyle(.ghost(block: true))
            .padding(.top, 12)
    }

    private func assign(_ player: RosterPlayer, _ role: RoleId?) {
        var roles = model.roster.validPreset
        roles[player.id] = role
        model.roster.preset.roles = roles
        picking = nil
    }
}

/// Code-Feld unten im Geheimmenü: schaltet die Kamera dauerhaft frei
private struct CodeSection: View {
    @Environment(CameraModel.self) private var camera
    @State private var code = ""
    @State private var wrong = false
    @FocusState private var typing: Bool

    var body: some View {
        if camera.unlocked {
            SectionTitle("Kamera")
            Hint(
                "Freigeschaltet. Einstellungen: mit 2 Fingern 3× tippen (nur wenn keine Aufnahme läuft). Start/Stopp: Action-Taste."
            )
        } else {
            SectionTitle("Code")
            HStack(spacing: 8) {
                TextField("", text: $code, prompt: Text("Code").foregroundStyle(Color(hex: 0x5B6270)))
                    .inputField(focused: typing)
                    .multilineTextAlignment(.leading)
                    .focused($typing)
                    .keyboardType(.numberPad)
                    .accessibilityLabel("Code")
                    .onChange(of: code) { old, new in
                        if new.count > 8 { code = String(new.prefix(8)) }
                        if !new.isEmpty { wrong = false }
                    }
                Button("OK") {
                    wrong = !camera.unlock(code)
                    code = ""
                }
                .buttonStyle(.yellowSmall())
                .disabled(code.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            if wrong { Hint("Falscher Code.") }
        }
    }
}

/// Umschalter mit zwei oder drei Feldern
struct Segmented<Value: Hashable>: View {
    struct Item {
        let value: Value
        let label: String
        var icon: String?
    }

    let label: String
    let items: [Item]
    let selection: Value
    let onSelect: (Value) -> Void

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items, id: \.value) { item in
                let isOn = item.value == selection
                Button { onSelect(item.value) } label: {
                    HStack(spacing: 4) {
                        if let icon = item.icon { Icon(name: icon, size: 26) }
                        Text(item.label).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(.nunito(.black, TextSize.body))
                    .foregroundStyle(isOn ? Color.ink : .white)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background {
                        if isOn {
                            Capsule()
                                .fill(LinearGradient.glossYellow.shadow(.inner(color: .white.opacity(0.7), radius: 0, y: 2)))
                                .shadow(color: .black.opacity(0.25), radius: 4, y: 3)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(ShrinkStyle(scale: 1))
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .padding(4)
        .background(.black.opacity(0.25), in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}

/// Kachel zum Auswählen, ausgewählt gelb
struct PickTile: View {
    let label: String
    var icon: String?
    let isOn: Bool
    var minHeight: CGFloat = 104
    var size = TextSize.caption
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if let icon { Icon(name: icon, size: 56) }
                Text(label).font(.nunito(.black, size)).multilineTextAlignment(.center)
            }
            .foregroundStyle(isOn ? Color.ink : .white)
            .padding(9)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background {
                Glass(radius: 16, tinted: false)
                if isOn { RoundedRectangle(cornerRadius: 16, style: .circular).fill(.glossYellow) }
            }
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(ShrinkStyle(scale: 0.96))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

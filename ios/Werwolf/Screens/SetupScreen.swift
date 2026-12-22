import SwiftUI
import WerwolfKit

struct SetupScreen: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @FocusState private var typing: Bool
    @State private var ordering = false
    @State private var info: RoleId?
    @State private var dialog: Dialog?
    /// Rolle, deren Zähler gerade von Hand geändert wurde – sie leuchtet nicht auf
    @State private var tapped: RoleId?
    @State private var flash = Flash()

    struct Flash: Equatable {
        var ids: Set<RoleId> = []
        var count = 0
    }

    var body: some View {
        let check = model.roster.validate()
        ScreenView(.petrol) {
            TopBar(title: "Spieler & Rollen") { model.show(.start) }
            EdgeScroll {
                Notice(ok: check.ok, text: check.message).padding(.top, 12)
                players(check.playerCount)
                roles(check)
            }
            Button("Spiel starten") { model.startGame() }
                .buttonStyle(.yellow)
                .disabled(!check.ok)
                .padding(.top, 12)
        }
        .onChange(of: model.roster.roles, rolesChanged)
        .sheet(isPresented: $ordering) { OrderSheet() }
        .sheet(item: $info) { RoleInfoSheet(roles: [$0], title: $0.def.name) }
        .dialog($dialog)
    }

    // MARK: Spieler

    @ViewBuilder private func players(_ count: Int) -> some View {
        SectionTitle("Spieler (\(count))")
        if count > 1 {
            Button("Reihenfolge antippen") { ordering = true }
                .buttonStyle(.ghost(block: true))
                .padding(.bottom, 12)
        }
        Panel {
            HStack(spacing: 8) {
                TextField(
                    "", text: $name,
                    prompt: Text("Name eingeben").foregroundStyle(Color(hex: 0x5B6270))
                )
                .inputField(focused: typing)
                .focused($typing)
                .textInputAutocapitalization(.words)
                .submitLabel(.done)
                .onSubmit {
                    if addName() { typing = true }
                }
                .onChange(of: name) { _, new in
                    if new.utf16.count > 24 { name = new.limited(to: 24) }
                }
                .accessibilityLabel("Neuer Spielername")
                Button("Hinzufügen") { addName() }
                    .buttonStyle(.yellowSmall())
                    .disabled(trimmedName.isEmpty)
            }
            .padding(8)
            PlayerList { player in
                dialog = Dialog(
                    title: "\(player.name) löschen?",
                    text:
                        "Der Name wird aus der gespeicherten Liste entfernt. Zum Aussetzen für eine Runde lieber den Schalter benutzen.",
                    confirm: "Löschen"
                ) {
                    withAnimation(Motion.ease(Motion.normal)) { model.roster.players.removeAll { $0.id == player.id } }
                }
            }
        }
        Hint(
            "Die Reihenfolge ist die Sitzreihenfolge im Kreis (im Uhrzeigersinn). Zum Ändern am Griff ☰ ziehen oder alle der Reihe nach antippen."
        )
        if !model.roster.players.isEmpty {
            Button("Alle Namen löschen") {
                dialog = Dialog(
                    title: "Alle Namen löschen?",
                    text:
                        "Die gespeicherte Spielerliste wird komplett geleert. Das kann nicht rückgängig gemacht werden.",
                    confirm: "Alle löschen"
                ) { model.roster.players = [] }
            }
            .buttonStyle(.ghost())
            .leading()
            .padding(.top, 12)
        }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    @discardableResult
    private func addName() -> Bool {
        let new = trimmedName
        guard !new.isEmpty else { return false }
        withAnimation(Motion.snappy()) { model.roster.players.append(RosterPlayer(name: new)) }
        name = ""
        return true
    }

    // MARK: Rollen

    @ViewBuilder private func roles(_ check: SetupCheck) -> some View {
        let counts = model.roster.roles
        let active = RoleId.allCases.filter { (counts[$0] ?? 0) > 0 }
        let others = RoleId.allCases.filter { (counts[$0] ?? 0) == 0 }

        SectionTitle("Aktive Rollen (\(check.cardCount))")
        Panel {
            if active.isEmpty {
                Text("Noch keine Rollen gewählt.")
                    .font(.nunito(.extraBold, TextSize.body))
                    .leading()
                    .padding(.horizontal, 16)
                    .frame(minHeight: 56)
            }
            ForEach(active, id: \.self) { role in
                if role != active.first { Line() }
                RoleRow(role: role, info: { info = role }) { counter(role, counts[role] ?? 0) }
            }
        }
        Button("Vorschlag für \(check.playerCount) Spieler") { model.roster.applySuggestion() }
            .buttonStyle(.ghost())
            .disabled(check.playerCount < 4)
            .leading()
            .padding(.top, 12)
        Hint(
            "Ändert sich die Zahl der Mitspieler, passen sich die Rollen automatisch an: Sonderrollen bleiben, Werwölfe und Dorfbewohner werden angepasst."
        )

        SectionTitle("Andere Rollen")
        Panel {
            ForEach(others, id: \.self) { role in
                if role != others.first { Line() }
                RoleRow(role: role, showsExtra: true, info: { info = role }) {
                    Button { change(role, 1) } label: { Text("+").font(.nunito(.black, 26)).foregroundStyle(.white) }
                        .buttonStyle(PlusStyle())
                        .accessibilityLabel("\(role.def.name) hinzufügen")
                }
            }
        }
        .padding(.bottom, 16)
    }

    private func counter(_ role: RoleId, _ n: Int) -> some View {
        HStack(spacing: 4) {
            Button { change(role, n - 1) } label: { Text("−").font(.nunito(.black, 26)) }
                .buttonStyle(RoundGlassStyle(scale: 0.9))
                .accessibilityLabel("\(role.def.name) weniger")
            RollNumber(value: n)
                .font(.nunito(.black, TextSize.title3))
                .frame(minWidth: 26)
                .background {
                    if flash.ids.contains(role) { CounterFlash().id(flash.count).padding(.horizontal, -6) }
                }
            if role.def.single {
                Text("max. 1").font(.nunito(.black, TextSize.caption)).opacity(0.7).frame(minWidth: 44)
            } else {
                Button { change(role, n + 1) } label: { Text("+").font(.nunito(.black, 26)) }
                    .buttonStyle(RoundGlassStyle(scale: 0.9))
                    .accessibilityLabel("\(role.def.name) mehr")
            }
        }
    }

    private func change(_ role: RoleId, _ n: Int) {
        tapped = role
        model.roster.setCount(role, n)
    }

    /// Zahlen, die sich ohne Tippen auf genau diesen Zähler ändern (Anpassung, Vorschlag, Dieb), leuchten kurz auf
    private func rolesChanged(_ old: RoleCounts, _ new: RoleCounts) {
        let changed = new.filter { $0.key != tapped && $0.value > 0 && old[$0.key] != $0.value }.keys
        tapped = nil
        if !changed.isEmpty { flash = Flash(ids: Set(changed), count: flash.count + 1) }
    }
}

extension RoleId: @retroactive Identifiable {
    public var id: String { rawValue }
}

extension String {
    /// Höchstens so viele UTF-16-Einheiten, ohne ein Zeichen zu zerteilen
    fileprivate func limited(to count: Int) -> String {
        var out = ""
        for c in self {
            if out.utf16.count + c.utf16.count > count { break }
            out.append(c)
        }
        return out
    }
}

extension View {
    func leading() -> some View { frame(maxWidth: .infinity, alignment: .leading) }

    /// Weißes Eingabefeld
    func inputField(focused: Bool) -> some View {
        font(.nunito(.extraBold, TextSize.body))
            .foregroundStyle(Color.ink)
            .tint(Color(hex: 0x2366D1))
            .autocorrectionDisabled()
            .padding(.horizontal, 18)
            .frame(minHeight: 48)
            .background(.white.opacity(0.92), in: RoundedRectangle(cornerRadius: 12, style: .circular))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .circular)
                    .strokeBorder(Color.sun, lineWidth: 2)
                    .opacity(focused ? 1 : 0)
            }
    }
}

/// Zeile einer Rolle mit Info-Knopf und Bedienung am Ende
private struct RoleRow<Trailing: View>: View {
    let role: RoleId
    var showsExtra = false
    let info: () -> Void
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 6) {
            Icon.row(role.rawValue, emoji: role.def.emoji, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(role.def.name)
                    .font(.nunito(.extraBold, TextSize.body))
                    .lineHeight(1.15, size: TextSize.body)
                    .fixedSize(horizontal: false, vertical: true)
                if showsExtra && role.def.expansion {
                    Text("Extra").font(.nunito(.extraBold, TextSize.tiny)).lineHeight(1, size: TextSize.tiny).opacity(0.7)
                }
            }
            .leading()
            Button(action: info) {
                Text("i")
                    .font(.nunito(.black, 13.6))
                    .frame(width: 24, height: 24)
                    .overlay { Circle().strokeBorder(lineWidth: 2) }
                    .opacity(0.85)
                    .frame(width: 40, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ShrinkStyle(scale: 1))
            .accessibilityLabel("Info zu \(role.def.name)")
            trailing
        }
        .padding(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 8))
        .frame(minHeight: 56)
    }
}

/// Grüner Plus-Knopf
private struct PlusStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 44, height: 44)
            .background {
                ZStack {
                    Circle().fill(Color(hex: 0x0F6A37)).shadow(color: .black.opacity(0.2), radius: 6, y: 3).offset(y: 3)
                    Circle().fill(
                        LinearGradient.vertical(
                            (Color(hex: 0x3CC274), 0), (Color(hex: 0x1F9D55), 0.6), (Color(hex: 0x168447), 1)
                        )
                        .shadow(.inner(color: .white.opacity(0.45), radius: 0, y: 2)))
                }
            }
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(configuration.isPressed ? Motion.ease(0.1) : Motion.spring(), value: configuration.isPressed)
    }
}

/// Zahl hat sich automatisch geändert: kurz gelb hinterlegt
private struct CounterFlash: View {
    @State private var lit = false

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .circular)
            .fill(Color(hex: 0xFFD21F, 0.4))
            .shadow(color: Color(hex: 0xFFD21F, 0.5), radius: 6)
            .opacity(lit ? 1 : 0)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(Motion.ease(0.1)) {
                    lit = true
                } completion: {
                    withAnimation(Motion.ease(0.5)) { lit = false }
                }
            }
    }
}

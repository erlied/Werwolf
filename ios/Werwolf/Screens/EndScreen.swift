import SwiftUI
import WerwolfKit

struct EndScreen: View {
    let state: GameState
    @Environment(AppModel.self) private var model

    private var backdrop: Backdrop.Kind { winner == .werwolf || winner == .weisserwolf ? .night : .day }
    private var winner: Winner { state.winner ?? .niemand }

    private var icon: String {
        switch winner {
        case .dorf: "dorf"
        case .werwolf: "wolfmond"
        case .liebespaar: "liebespaar"
        case .weisserwolf: "weisserwolf"
        case .niemand: "grab"
        }
    }

    var body: some View {
        ScreenView(backdrop) {
            EdgeScroll {
                head
                table
                Button("↩\u{FE0E} Letzten Schritt zurücknehmen") { model.undo() }
                    .buttonStyle(.ghost(block: true))
                    .padding(.top, 16)
            }
            VStack(spacing: 8) {
                Button("Neue Runde") { model.endSession(to: .setup) }.buttonStyle(.yellow)
                Button("Zur Startseite") { model.endSession(to: .start) }.buttonStyle(.ghost(block: true))
            }
            .padding(.top, 12)
        }
        .onAppear { Haptics.play(.success) }
    }

    private var head: some View {
        VStack(spacing: 0) {
            Icon(name: icon, size: 150, shadow: (0.35, 12, 12))
                .enter(scale: 0.85, Motion.spring(0.5))
            Text(winner.label)
                .font(.nunito(.black, TextSize.large))
                .lineHeight(1.1, size: TextSize.large)
                .titleShadow()
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            Hint("Nach \(state.night) \(state.night == 1 ? "Nacht" : "Nächten") · Alle Rollen:")
        }
        .multilineTextAlignment(.center)
        .padding(EdgeInsets(top: 16, leading: 0, bottom: 8, trailing: 0))
    }

    private var table: some View {
        let players = state.players.filter(state.isWinner) + state.players.filter { !state.isWinner($0) }
        // Zeilen blenden gestaffelt ein – zusammen höchstens 0,3 s Versatz
        let step = min(0.04, 0.3 / Double(max(1, players.count - 1)))
        return VStack(spacing: 0) {
            ForEach(Array(players.enumerated()), id: \.element.id) { i, p in
                VStack(spacing: 0) {
                    if i > 0 { Line() }
                    EndRow(state: state, player: p, delay: Double(i) * step)
                }
                .enter(y: 10, delay: 0.12 + Double(i) * step)
            }
        }
        .padding(1)
        .background {
            backdrop.glassTint
            Color.black.opacity(0.2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .circular).strokeBorder(.white.opacity(0.2)) }
    }
}

private struct EndRow: View {
    let state: GameState
    let player: Player
    let delay: Double

    var body: some View {
        let won = state.isWinner(player)
        HStack(spacing: 12) {
            Icon.row(player.role.rawValue, emoji: player.role.def.emoji)
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(player.name + " ")
                    if state.lovers?.contains(player.id) == true { Text("❤️").accessibilityLabel("verliebt") }
                    if state.captain == player.id { Text("🎖️").accessibilityLabel("Hauptmann") }
                }
                .font(.nunito(.black, TextSize.body))
                Text(role).font(.nunito(.bold, TextSize.sub)).opacity(0.85)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .trailing, spacing: 0) {
                if won { Text("🏆 Sieger") }
                Text(player.removed ? "verlassen" : player.alive ? "lebt" : "tot")
            }
            .font(.nunito(.black, TextSize.caption))
            .opacity(0.85)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .frame(minHeight: 56)
        .background {
            if won {
                Color.sun.opacity(0.2)
                WinnerGlow(delay: 0.4 + delay)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var role: String {
        var text = player.role.def.name
        if player.startRole != player.role { text += " (war \(player.startRole.def.name))" }
        if player.infected { text += " · infiziert" }
        return text
    }
}

/// Sieger-Zeilen leuchten einmal kurz auf
private struct WinnerGlow: View {
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var lit = false

    var body: some View {
        LinearGradient(
            colors: [Color(hex: 0xFFD63C, 0.1), Color(hex: 0xFFE06E, 0.38), Color(hex: 0xFFD63C, 0.1)],
            startPoint: .leading, endPoint: .trailing
        )
        .overlay { Rectangle().strokeBorder(Color(hex: 0xFFE482, 0.55), lineWidth: 1.5) }
        .opacity(lit ? 1 : 0)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(Motion.ease(0.28).delay(delay)) {
                lit = true
            } completion: {
                withAnimation(Motion.ease(0.52)) { lit = false }
            }
        }
    }
}

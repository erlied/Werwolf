import SwiftUI
import WerwolfKit

struct StartScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.screenSize) private var screen
    @State private var taps = SecretPattern()
    @State private var secret = false
    @State private var dialog: Dialog?

    var body: some View {
        let check = model.roster.validate()
        ScreenView(.petrol) {
            EdgeScroll {
                art
                Text("Werwölfe")
                    .font(.nunito(.black, 40))
                    .tracking(-0.4)
                    .lineHeight(1.05, size: 40)
                    .shadow(color: .black.opacity(0.18), radius: 0, y: 3)
                    .shadow(color: .black.opacity(0.3), radius: 12, y: 8)
                    .accessibilityAddTraits(.isHeader)
                Text("Erzähler-Hilfe für Düsterwald")
                    .font(.nunito(.bold, TextSize.sub))
                    .opacity(0.8)
                    .padding(EdgeInsets(top: 8, leading: 0, bottom: 24, trailing: 0))
                VStack(spacing: 12) {
                    if model.saved != nil { resume }
                    Panel {
                        MenuRow(icon: "dorf", label: "Spieler (\(check.playerCount))", value: "\(check.cardCount) Rollen") {
                            model.show(.setup)
                        }
                        Line()
                        MenuRow(icon: "zahnrad", label: "Erweitert") { model.show(.settings) }
                    }
                    if !check.ok { Notice(ok: false, text: check.message) }
                }
                .padding(.horizontal, 16)
            }
            Button(model.saved == nil ? "Spiel starten" : "Neues Spiel starten") { model.startGame() }
                .buttonStyle(.yellow)
                .disabled(!check.ok)
                .padding(.top, 12)
        }
        .multilineTextAlignment(.center)
        .sheet(isPresented: $secret) { PresetSheet() }
        .dialog($dialog)
    }

    private var art: some View {
        let width = min(screen.width * 0.58, 230)
        return Image("card-art")
            .resizable()
            .scaledToFill()
            .frame(width: width, height: width * 7 / 5)
            .overlay(alignment: .bottomTrailing) {
                if model.roster.preset.active {
                    Circle().fill(.white.opacity(0.55)).frame(width: 4, height: 4).padding(13)
                        .accessibilityHidden(true)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .circular))
            .overlay {
                RoundedRectangle(cornerRadius: 24, style: .circular).strokeBorder(Color(hex: 0xF4E7C9), lineWidth: 4)
            }
            .shadow(color: .black.opacity(0.45), radius: 25, y: 20)
            .rotationEffect(.degrees(-3))
            .onTapGesture {
                if taps.tap(at: ProcessInfo.processInfo.systemUptime) { secret = true }
            }
            .padding(EdgeInsets(top: 24, leading: 0, bottom: 16, trailing: 0))
            .accessibilityElement()
            .accessibilityAddTraits(.isImage)
            .accessibilityLabel("Wolf heult vor dem Vollmond im Wald")
    }

    private var resume: some View {
        Panel {
            HStack(spacing: 12) {
                Icon.row("play")
                Text("Spiel fortsetzen?")
                    .font(.nunito(.extraBold, TextSize.body))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            Line()
            HStack(spacing: 8) {
                Button("Fortsetzen") { model.resume() }.buttonStyle(.yellowSmall(block: true))
                Button("Verwerfen") {
                    dialog = Dialog(
                        title: "Gespeichertes Spiel verwerfen?",
                        text:
                            "Der Spielstand wird gelöscht und kann nicht wiederhergestellt werden. Die Spielerliste bleibt erhalten.",
                        confirm: "Verwerfen"
                    ) { model.discardSaved() }
                }
                .buttonStyle(.ghost(block: true))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }
}

/// Zeile, die weiterführt
struct MenuRow: View {
    let icon: String
    let label: String
    var value = ""
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Icon.row(icon)
                Text(label).frame(maxWidth: .infinity, alignment: .leading)
                if !value.isEmpty { Text(value).opacity(0.75) }
                Text("›").font(.nunito(.extraBold, 22)).opacity(0.6).accessibilityHidden(true)
            }
            .font(.nunito(.extraBold, TextSize.body))
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
        }
        .buttonStyle(RowStyle())
    }
}

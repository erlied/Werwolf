import SwiftUI
import WerwolfKit

/// Reihenfolge durch Antippen: Der erste Tipp wird Platz 1, der zweite Platz 2 …
/// Angetippte rutschen nach oben, nochmal tippen nimmt jemanden wieder heraus.
/// Jeder Tipp wird sofort übernommen.
struct OrderSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Reihenfolge beim Öffnen: Wer noch nicht dran war, bleibt darin stehen
    @State private var before: [RosterPlayer]?
    @State private var taps: [String] = []

    var body: some View {
        let players = model.roster.activePlayers
        SheetView(title: "Reihenfolge", full: true) {
            Hint(
                taps.count == players.count
                    ? "Alle haben einen Platz."
                    : "Tippe an, wer auf Platz \(taps.count + 1) sitzt. Es geht im Uhrzeigersinn weiter.")
            Panel {
                ForEach(players) { p in
                    let place = taps.firstIndex(of: p.id).map { $0 + 1 }
                    Button { tap(p.id) } label: {
                        HStack(spacing: 12) {
                            badge(place)
                            Text(p.name).leading()
                        }
                        .font(.nunito(.extraBold, TextSize.body))
                        .padding(.horizontal, 16)
                        .frame(minHeight: 57)
                        .overlay(alignment: .top) { if p.id != players.first?.id { Line() } }
                    }
                    .buttonStyle(RowStyle())
                    .accessibilityLabel(place.map { "\(p.name), Platz \($0)" } ?? p.name)
                    .accessibilityAddTraits(place == nil ? [] : .isSelected)
                }
            }
            .padding(.vertical, 12)
            Button("Von vorne") { change([]) }
                .buttonStyle(.ghost(block: true))
                .disabled(taps.isEmpty)
        }
        .onAppear { if before == nil { before = model.roster.players } }
    }

    @ViewBuilder private func badge(_ place: Int?) -> some View {
        if let place {
            Text(verbatim: "\(place)")
                .font(.nunito(.black, TextSize.body))
                .foregroundStyle(Color.ink)
                .frame(width: 32, height: 32)
                .background(Color.sun, in: Circle())
        } else {
            Circle()
                .strokeBorder(.white.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [4, 3.2]))
                .frame(width: 32, height: 32)
        }
    }

    private func tap(_ id: String) {
        change(taps.contains(id) ? taps.filter { $0 != id } : taps + [id])
    }

    private func change(_ next: [String]) {
        Haptics.play(.selection)
        withAnimation(reduceMotion ? nil : Motion.easeOut(0.25)) {
            taps = next
            model.roster.players = orderByTaps(before ?? model.roster.players, next)
        }
    }
}

import SwiftUI
import WerwolfKit

struct ReadyScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScreenView(.night) {
            TopBar(backLabel: "Zurück zum Verteilen") { model.backToDealing() }
            VStack(spacing: 16) {
                Icon(name: "wolfmond", emoji: "🌕", size: 170, shadow: (0.4, 15, 14))
                    .floating()
                    .enter(scale: 0.85, Motion.spring(Motion.slow))
                Text("Alle bereit?")
                    .font(.nunito(.black, TextSize.large))
                    .lineHeight(1.1, size: TextSize.large)
                    .titleShadow()
                    .accessibilityAddTraits(.isHeader)
                    .enter(y: 8, delay: 0.08)
                Text("Das Spiel beginnt gleich.")
                    .font(.nunito(.extraBold, TextSize.title3))
                    .opacity(0.85)
                    .enter(y: 8, delay: 0.14)
                Text("Ab jetzt hat nur noch der Erzähler das Handy.")
                    .font(.nunito(.extraBold, 15))
                    .opacity(0.7)
                    .enter(y: 8, delay: 0.2)
            }
            .multilineTextAlignment(.center)
            .frame(maxHeight: .infinity)
            Button("Start") { model.beginNight() }
                .buttonStyle(.yellow)
                .padding(.top, 12)
        }
    }
}

import SwiftUI
import WerwolfKit

/// Rollenhilfe: Beschreibung einer oder mehrerer Rollen
struct RoleInfoSheet: View {
    let roles: [RoleId]
    var title = "Rollenhilfe"
    var captain = false

    var body: some View {
        SheetView(title: title) {
            ForEach(Array(roles.enumerated()), id: \.element) { i, id in
                if i > 0 { Line() }
                item(id.rawValue, id.def.name, "Team: \(id.def.team.label)", id.def.description)
            }
            if captain {
                Line()
                item("hauptmann", HauptmannInfo.name, "Titel, keine Karte", HauptmannInfo.description)
            }
        }
    }

    private func item(_ icon: String, _ name: String, _ team: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Icon(name: icon, size: 56)
            VStack(alignment: .leading, spacing: 0) {
                Text(name)
                    .font(.nunito(.black, TextSize.body))
                    .accessibilityAddTraits(.isHeader)
                Text(team)
                    .textCase(.uppercase)
                    .font(.nunito(.black, TextSize.tiny))
                    .tracking(TextSize.tiny * 0.08)
                    .opacity(0.7)
                Text(text)
                    .font(.nunito(.bold, TextSize.sub))
                    .opacity(0.9)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 12)
    }
}

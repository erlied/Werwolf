import SwiftUI
import WerwolfKit

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model

    private struct Option {
        let key: WritableKeyPath<Settings, Bool>
        let icon: String
        let label: String
        let hint: String
    }

    private static let options = [
        Option(
            key: \.revealRoles, icon: "grab", label: "Rolle der Toten aufdecken",
            hint: "Beim Verkünden eines Todes wird auch die Rolle genannt."),
        Option(
            key: \.witchSelfHeal, icon: "heiltrank", label: "Hexe darf sich selbst retten",
            hint: "Ist die Hexe das Opfer, darf sie ihren Heiltrank für sich benutzen."),
        Option(
            key: \.captainElection, icon: "hauptmann", label: "Hauptmann-Wahl",
            hint: "Am ersten Tag wählt das Dorf einen Hauptmann mit doppelter Stimme."),
        Option(
            key: \.loversShowCards, icon: "liebespaar", label: "Verliebte zeigen sich die Karten",
            hint: "Laut Anleitung aus: Die Verliebten erkennen sich nur, ohne ihre Rolle zu verraten."),
        Option(
            key: \.hunterAlways, icon: "jaeger", label: "Jäger schießt bei jedem Tod",
            hint:
                "Laut Anleitung aus: Er schießt nur, wenn ihn die Werwölfe töten oder das Dorf ihn hinrichtet – nicht bei Gift oder Liebeskummer."
        ),
    ]

    var body: some View {
        ScreenView(.petrol) {
            TopBar(title: "Erweitert") { model.show(.start) }
            EdgeScroll {
                SectionTitle("Hausregeln")
                Panel {
                    ForEach(Self.options.indices, id: \.self) { i in
                        if i > 0 { Line() }
                        row(Self.options[i])
                    }
                }
                Hint(
                    "Alles bleibt auf diesem Gerät gespeichert. Die App braucht kein Internet, keine Anmeldung und sammelt keine Daten.",
                    top: 24)
            }
        }
    }

    private func row(_ option: Option) -> some View {
        let isOn = model.roster.settings[keyPath: option.key]
        return Button {
            Haptics.play(.selection)
            model.roster.settings[keyPath: option.key].toggle()
        } label: {
            HStack(spacing: 12) {
                Icon.row(option.icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(option.label).font(.nunito(.extraBold, TextSize.body))
                    Text(option.hint).font(.nunito(.bold, TextSize.sub)).opacity(0.8)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                Switch(isOn: isOn)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
        }
        .buttonStyle(RowStyle())
        .switchTraits(option.label, hint: option.hint, isOn: isOn)
    }
}

extension View {
    /// VoiceOver: wie ein Schalter von iOS
    func switchTraits(_ label: String, hint: String = "", isOn: Bool) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(label)
            .accessibilityHint(hint)
            .accessibilityValue(isOn ? "Ein" : "Aus")
            .accessibilityAddTraits([.isButton, .isToggle])
    }
}

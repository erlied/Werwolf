import SwiftUI

/// Gerüst eines Bildschirms: Hintergrund bis an den Rand, Inhalt in den sicheren Bereichen, höchstens 560 pt breit
struct ScreenView<Back: View, Content: View>: View {
    /// Farbton, den Glasflächen auf diesem Hintergrund annehmen
    var tint = Backdrop.Kind.petrol
    @ViewBuilder let background: Back
    @ViewBuilder let content: Content

    @Environment(\.screenSize) private var screen

    var body: some View {
        VStack(spacing: 0) { content }
            .padding(EdgeInsets(top: 8, leading: 16, bottom: 16, trailing: 16))
            .frame(maxWidth: screen.width >= 600 ? 560 : .infinity, maxHeight: .infinity, alignment: .top)
            .frame(maxWidth: .infinity)
            .background { background.ignoresSafeArea() }
            .ignoresSafeArea(.keyboard)
            .environment(\.backdrop, tint)
    }
}

extension ScreenView where Back == Backdrop {
    init(_ kind: Backdrop.Kind, @ViewBuilder content: () -> Content) {
        self.init(tint: kind, background: { Backdrop(kind) }, content: content)
    }
}

/// Kopfzeile mit Zurück-Knopf und mittigem Titel
struct TopBar: View {
    var title = ""
    var backLabel = "Zurück"
    let onBack: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onBack) { LineIcon(.back) }
                .buttonStyle(RoundGlassStyle())
                .accessibilityLabel(backLabel)
            Text(title)
                .font(.nunito(.black, TextSize.title2))
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityHidden(title.isEmpty)
            Color.clear.frame(width: 44, height: 1)
        }
        .frame(minHeight: 52)
    }
}

/// Scrollbereich bis an den Bildschirmrand
struct EdgeScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 0) { content }
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.bottom, 1)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .padding(.horizontal, -16)
    }
}

/// Umbrechendes Raster mit gleich breiten Spalten
func grid(minimum: CGFloat) -> [GridItem] {
    [GridItem(.adaptive(minimum: minimum), spacing: 8, alignment: .top)]
}

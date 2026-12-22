import SwiftUI

/// Inhalt eines Blatts: Griff, Titel und „Fertig“. Öffnen, Ziehen und Schließen übernimmt iOS.
struct SheetView<Content: View>: View {
    let title: String
    /// so hoch wie möglich; sonst so hoch wie der Inhalt
    var full = false
    /// Texte mittig statt links
    var centered = false
    @ViewBuilder let content: Content

    @Environment(\.dismiss) private var dismiss
    @Environment(\.sheetLevel) private var level
    @State private var contentHeight: CGFloat = 0
    @State private var headHeight: CGFloat = 0

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                Capsule().fill(.white.opacity(0.35)).frame(width: 36, height: 5).padding(.vertical, 8)
                    .accessibilityHidden(true)
                HStack(spacing: 8) {
                    Text(title)
                        .font(.nunito(.black, TextSize.title2))
                        .fullWidth()
                        .accessibilityAddTraits(.isHeader)
                    Button("Fertig") { dismiss() }
                        .font(.nunito(.black, TextSize.body))
                        .foregroundStyle(Color.sun)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .frame(minHeight: 44)
                .padding(.horizontal, 16)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
            ScrollView {
                VStack(spacing: 0) { content }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .multilineTextAlignment(centered ? .center : .leading)
        .font(.nunito(.bold, TextSize.body))
        .foregroundStyle(.white)
        .cameraSheetHost()
        .environment(\.sheetLevel, level + 1)
        .environment(\.backdrop, .petrol)
        .environment(\.insideGlass, false)
        .environment(\.onGreen, false)
        .presentationDetents(full || contentHeight == 0 ? [.large] : [.height(headHeight + contentHeight + 16)])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(20)
        .presentationBackground(Color.petrol)
    }
}

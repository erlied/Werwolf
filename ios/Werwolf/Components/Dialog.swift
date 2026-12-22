import SwiftUI

/// Rückfrage als weiße Karte in der Mitte
struct Dialog {
    let title: String
    let text: String
    let confirm: String
    let action: () -> Void
}

extension View {
    /// Zeigt eine Rückfrage über allem, auch über Blättern
    func dialog(_ dialog: Binding<Dialog?>) -> some View {
        modifier(DialogPresenter(dialog: dialog))
    }
}

private struct DialogPresenter: ViewModifier {
    @Binding var dialog: Dialog?
    @State private var presented = false
    /// Ebene für die Kamera-Einstellungen, die sich auch über einer Rückfrage öffnen lassen
    @State private var level = 1

    func body(content: Content) -> some View {
        content
            .onChange(of: dialog != nil) { _, open in
                guard open else { return }
                level = CameraModel.shared.topLevel + 1
                set(true)
            }
            // Ohne die Bewegung von iOS: Karte und Abdunklung blenden selbst ein und aus
            .fullScreenCover(isPresented: $presented) {
                if let dialog {
                    DialogCard(dialog: dialog) { confirmed in
                        set(false)
                        self.dialog = nil
                        if confirmed { dialog.action() }
                    }
                    .cameraSheetHost()
                    .environment(\.sheetLevel, level)
                    .presentationBackground(.clear)
                }
            }
    }

    private func set(_ open: Bool) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { presented = open }
    }
}

private struct DialogCard: View {
    let dialog: Dialog
    let onClose: (_ confirmed: Bool) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var closing = false

    var body: some View {
        ZStack {
            Color.black.opacity(shown ? 0.45 : 0)
                .onTapGesture { close(false) }
                .accessibilityHidden(true)
            card
                .scaleEffect(shown || reduceMotion ? 1 : closing ? 0.94 : 0.9)
                .opacity(shown ? 1 : 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .allowsHitTesting(!closing)
        .onAppear {
            withAnimation(reduceMotion ? Motion.ease() : Motion.spring()) { shown = true }
        }
    }

    private var card: some View {
        VStack(spacing: 0) {
            Text(dialog.title)
                .font(.nunito(.black, TextSize.title3))
                .accessibilityAddTraits(.isHeader)
            Text(dialog.text)
                .font(.nunito(.bold, TextSize.sub))
                .foregroundStyle(Color.ink2)
                .padding(.top, 8)
            VStack(spacing: 8) {
                Button(dialog.confirm) { close(true) }.buttonStyle(.yellowSmall(block: true))
                Button("Abbrechen") { close(false) }.buttonStyle(.ghost(block: true))
            }
            .padding(.top, 20)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .padding(20)
        .frame(maxWidth: 320)
        .environment(\.onPaper, true)
        .paper(radius: 20)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape) { close(false) }
    }

    private func close(_ confirmed: Bool) {
        guard !closing else { return }
        closing = true
        withAnimation(Motion.ease()) {
            shown = false
        } completion: {
            onClose(confirmed)
        }
    }
}

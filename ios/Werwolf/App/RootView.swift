import SwiftUI
import WerwolfKit

/// Zeigt den aktuellen Bildschirm und gleitet beim Wechsel in Laufrichtung
struct RootView: View {
    let model: AppModel

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let screen = model.screen
        GeometryReader { geo in
            ZStack {
                content(screen)
                    .id(screen)
                    // der alte Bildschirm liegt oben und blendet über dem neuen aus
                    .zIndex(-Double(model.navigations))
                    .transition(
                        .asymmetric(
                            insertion: .modifier(active: Slide(model, .enter), identity: Slide(model, .rest)),
                            removal: .modifier(active: Slide(model, .leave), identity: Slide(model, .rest))))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .animation(reduceMotion ? Motion.ease() : Motion.easeOut(), value: screen)
            .enter(y: 12, Motion.easeOut(0.32))
            .environment(\.screenSize, geo.fullSize)
        }
        .ignoresSafeArea(.keyboard)
        .background { Color.petrol.ignoresSafeArea() }
        .cameraSheetHost()
        .environment(model)
        .environment(CameraModel.shared)
        .font(.nunito(.bold, TextSize.body))
        .foregroundStyle(.white)
    }

    @ViewBuilder private func content(_ screen: AppModel.Screen) -> some View {
        switch screen {
        case .start: StartScreen()
        case .setup: SetupScreen()
        case .settings: SettingsScreen()
        case .deal:
            if let s = model.session { DealScreen(state: s.store.state, index: s.dealIndex) }
        case .ready: ReadyScreen()
        case .game:
            if let s = model.session { GameScreen(store: s.store) }
        case .end:
            if let s = model.session { EndScreen(state: s.store.state) }
        }
    }
}

/// Gleiten beim Bildschirmwechsel. Fragt die Richtung erst im Moment der Bewegung ab, denn der
/// ausgehende Bildschirm behält sonst die Richtung, mit der er einmal hereinkam.
private struct Slide: ViewModifier {
    enum Phase { case enter, rest, leave }

    let model: AppModel
    let phase: Phase

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ model: AppModel, _ phase: Phase) {
        self.model = model
        self.phase = phase
    }

    func body(content: Content) -> some View {
        content.offset(x: offset).opacity(phase == .rest ? 1 : 0)
    }

    private var offset: CGFloat {
        guard phase != .rest, !reduceMotion else { return 0 }
        let forward: CGFloat =
            switch model.direction {
            case .none: 0
            case .forward: 24
            case .back: -24
            }
        return phase == .enter ? forward : -forward
    }
}

private extension GeometryProxy {
    /// samt der sicheren Bereiche
    var fullSize: CGSize {
        let edges = safeAreaInsets
        return CGSize(
            width: size.width + edges.leading + edges.trailing, height: size.height + edges.top + edges.bottom)
    }
}

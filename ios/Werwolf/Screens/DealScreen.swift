import SwiftUI
import WerwolfKit

struct DealScreen: View {
    let state: GameState
    let index: Int

    @Environment(AppModel.self) private var model
    @Environment(\.screenSize) private var screen
    /// Wessen Karte schon angehoben war
    @State private var seenBy: String?
    @State private var ghost: Ghost?
    @State private var lift = Lift()

    /// Vorderseite der vorigen Karte, die beim Weitergeben noch kurz hinausgleitet (nie die Rolle!)
    struct Ghost: Equatable {
        let number: Int
        let name: String
        let y: CGFloat
        let forward: Bool
    }

    /// Aktueller Versatz der Karte, ohne dass jede Bewegung den ganzen Bildschirm neu aufbaut
    @MainActor final class Lift { var y: CGFloat = 0 }

    private var players: [Player] { state.inGame }

    var body: some View {
        let players = players
        let player = players[min(index, players.count - 1)]
        let isLast = index + 1 >= players.count
        ScreenView(.green) {
            HStack(spacing: 8) {
                Button { index == 0 ? model.endSession(to: .setup) : move(to: index - 1) } label: { LineIcon(.back) }
                    .buttonStyle(RoundGlassStyle(fill: .green))
                    .accessibilityLabel(index == 0 ? "Abbrechen" : "Vorherige Karte")
                HStack(spacing: 0) {
                    Text("Karte ")
                    RollNumber(value: index + 1)
                    Text(" von \(players.count)")
                }
                .font(.nunito(.black, TextSize.sub))
                .opacity(0.7)
                .padding(.top, 8)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Karte \(index + 1) von \(players.count)")
                Color.clear.frame(width: 44, height: 1)
            }
            .frame(minHeight: 52)

            (Text("Gib das Handy an ") + Text(player.name).font(.nunito(.black, TextSize.sub))
                + Text(
                    ". Zieh die Karte nach oben, um deine Rolle zu sehen. Achte darauf, dass niemand sonst sie sieht!"))
                .font(.nunito(.extraBold, TextSize.sub))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 320)
                .padding(.top, 8)

            stage(player)
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Button(isLast ? "Fertig" : "Weitergeben") {
                if isLast { model.finishDealing() } else { move(to: index + 1) }
            }
            .buttonStyle(.yellow)
            .disabled(seenBy != player.id)
            .frame(minHeight: 72, alignment: .bottom)
        }
        .foregroundStyle(Color.greenInk)
        .environment(\.onGreen, true)
    }

    private func stage(_ player: Player) -> some View {
        let width = min(screen.width * 0.74, 300, (screen.height - 330) * 0.72)
        let size = CGSize(width: width, height: width * 7 / 5)
        return ZStack {
            if let ghost {
                GhostCard(ghost: ghost, size: size, screenWidth: screen.width) {
                    if self.ghost == ghost { self.ghost = nil }
                }
                .id(ghost.number)
            }
            DealSlot(player: player, size: size, lift: lift, from: ghost?.forward) { seenBy = player.id }
                // Jede Karte ist eine eigene Ansicht und liegt im ersten Bild unten: Die Rolle blitzt nie auf
                .id(player.id)
        }
    }

    private func move(to next: Int) {
        ghost = Ghost(
            number: (ghost?.number ?? 0) + 1, name: players[min(index, players.count - 1)].name, y: lift.y,
            forward: next > index)
        lift.y = 0
        seenBy = nil
        model.setDealIndex(next)
    }
}

/// Eine Rolle mit ihrer Karte darüber. Beim Weitergeben gleiten beide gemeinsam herein.
private struct DealSlot: View {
    let player: Player
    let size: CGSize
    let lift: DealScreen.Lift
    /// Von rechts (vorwärts), von links (zurück) oder ohne Bewegung
    let from: Bool?
    let onSeen: () -> Void

    @Environment(\.screenSize) private var screen
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false
    @State private var y: CGFloat = 0
    @State private var lifted = false
    @State private var seen = false
    @State private var touch: Touch?
    @GestureState private var touching = false

    private struct Touch {
        let base: CGFloat
        var moved = false
        var meter = FlickMeter()
    }

    private var maxLift: CGFloat { size.height * 0.9 }

    var body: some View {
        let entry: CGFloat = arrived || reduceMotion ? 0 : from.map { $0 ? 1 : -1 } ?? 0
        ZStack {
            role.accessibilityHidden(!seen)
            DealCard(name: player.name, size: size, showsSwipe: true)
                .rotationEffect(.degrees(y / 60))
                .offset(y: y)
                .gesture(drag)
                .accessibilityElement()
                .accessibilityAddTraits(.isButton)
                .accessibilityLabel(
                    "Karte von \(player.name). Nach oben ziehen oder tippen, um die Rolle zu sehen.")
                .accessibilityAction { set(up: !lifted) }
        }
        .rotationEffect(.degrees(entry * 4))
        .offset(x: entry * screen.width)
        .opacity(reduceMotion && !arrived ? 0 : 1)
        .onAppear {
            guard from != nil else { return arrived = true }
            withAnimation(reduceMotion ? Motion.ease() : Motion.snappy(Motion.slow)) { arrived = true }
        }
        .onChange(of: touching) { _, now in
            // Abgebrochene Gesten (Anruf, Mitteilungszentrale) decken nie etwas auf
            if !now, touch != nil {
                touch = nil
                set(up: false)
            }
        }
    }

    private var role: some View {
        let def = player.startRole.def
        return VStack(spacing: 0) {
            Icon(name: def.id.rawValue, emoji: def.emoji, size: 104, shadow: (0.2, 6, 8))
            Text(def.name)
                .font(.nunito(.black, TextSize.title1))
                .lineHeight(1.1, size: TextSize.title1)
                .foregroundStyle(Color.ink)
                .padding(.top, 8)
            Text("Team \(def.team.label)")
                .textCase(.uppercase)
                .font(.nunito(.black, TextSize.caption))
                .tracking(TextSize.caption * 0.08)
                .padding(.top, 4)
            Text(def.short)
                .font(.nunito(.bold, TextSize.sub))
                .padding(.top, 8)
        }
        .foregroundStyle(Color.ink2)
        .multilineTextAlignment(.center)
        .minimumScaleFactor(0.6)
        .padding(EdgeInsets(top: 20, leading: 16, bottom: 24, trailing: 16))
        .frame(width: size.width, height: size.height, alignment: .bottom)
        .paper(radius: 26)
        .accessibilityElement(children: .combine)
    }

    // MARK: Ziehen, Schnippen, Tippen

    private var drag: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .global)
            .updating($touching) { _, state, _ in state = true }
            .onChanged { value in
                var t = touch ?? Touch(base: lifted ? -maxLift : 0)
                t.meter.add(value.location.y, at: value.time.timeIntervalSinceReferenceDate)
                if abs(value.translation.height) > 6 { t.moved = true }
                touch = t
                y = (t.base + value.translation.height).clamped(-maxLift, 0)
                lift.y = y
                if y < -maxLift * 0.45 { markSeen() }
            }
            .onEnded { value in
                guard let t = touch else { return }
                touch = nil
                let speed = t.meter.velocity(at: value.time.timeIntervalSinceReferenceDate)
                set(up: CardRelease.decide(moved: t.moved, lifted: lifted, velocity: speed) == .up)
            }
    }

    /// Karte anheben (bleibt oben) oder hinlegen
    private func set(up: Bool) {
        lifted = up
        lift.y = up ? -maxLift : 0
        withAnimation(reduceMotion ? nil : Motion.spring(Motion.slow)) { y = lift.y }
        if up {
            markSeen()
            Haptics.play(.light)
        }
    }

    private func markSeen() {
        guard !seen else { return }
        seen = true
        onSeen()
    }
}

/// Vorderseite einer Karte
private struct DealCard: View {
    let name: String
    let size: CGSize
    var showsSwipe = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .circular)
        Image("card-art")
            .resizable()
            .scaledToFill()
            .frame(width: size.width - 10, height: size.height - 10)
            .overlay(alignment: .top) {
                Text(name)
                    .font(.nunito(.black, TextSize.large))
                    .lineHeight(1.05, size: TextSize.large)
                    .multilineTextAlignment(.center)
                    .padding(EdgeInsets(top: 20, leading: 12, bottom: 32, trailing: 12))
                    .frame(maxWidth: .infinity)
                    .background(LinearGradient.vertical((Color(hex: 0x061419, 0.75), 0), (Color(hex: 0x061419, 0), 1)))
            }
            .overlay(alignment: .bottom) {
                if showsSwipe {
                    VStack(spacing: 2) {
                        LineIcon(.up, size: 28).nudging()
                        Text("nach oben ziehen").font(.nunito(.black, TextSize.sub))
                    }
                    .shadow(color: .black.opacity(0.6), radius: 1.5, y: 1)
                    .padding(.bottom, 12)
                }
            }
            .foregroundStyle(.white)
            .frame(width: size.width, height: size.height)
            .background(Color(hex: 0x0B2230))
            .clipShape(shape)
            .overlay { shape.strokeBorder(Color(hex: 0xF4E7C9), lineWidth: 5) }
            .background { shape.fill(.black).shadow(color: .black.opacity(0.3), radius: 20, y: 18) }
            .contentShape(shape)
    }
}

/// Vorige Karte beim Hinausgleiten
private struct GhostCard: View {
    let ghost: DealScreen.Ghost
    let size: CGSize
    let screenWidth: CGFloat
    let onGone: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var gone = false

    var body: some View {
        let side: CGFloat = ghost.forward ? -1 : 1
        let slides = gone && !reduceMotion
        DealCard(name: ghost.name, size: size)
            .rotationEffect(.degrees(ghost.y / 60 + (slides ? side * 6 : 0)))
            .offset(x: slides ? side * (screenWidth / 2 + size.width * 0.6) : 0, y: ghost.y)
            .opacity(gone ? (reduceMotion ? 0 : 0.6) : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear {
                withAnimation(reduceMotion ? Motion.ease() : Motion.easeIn()) {
                    gone = true
                } completion: {
                    onGone()
                }
            }
    }
}

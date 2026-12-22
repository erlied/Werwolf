import SwiftUI
import WerwolfKit

struct GameScreen: View {
    let store: GameStore

    @Environment(AppModel.self) private var model
    @State private var step = StepState()
    @State private var paused = false
    @State private var help = false
    @State private var admin = false
    @State private var abort = false

    enum Stage { case read, pick, confirm }

    /// Eingabe zum aktuellen Spielschritt; gehört zu genau einer `revision` und ist danach hinfällig
    struct StepState: Equatable {
        var revision = -1
        var stage = Stage.read
        var picked: [String] = []
        /// zuletzt zurückgegangen (nur für die Einblend-Richtung)
        var back = false
    }

    private var current: StepState {
        step.revision == model.revision ? step : StepState(revision: model.revision, back: model.steppedBack)
    }

    var body: some View {
        let state = store.state
        let prompt = state.prompt
        let isDay = state.phase == .day
        let now = current
        ScreenView(tint: isDay ? .day : .night) {
            // Nacht liegt unten, der Tag blendet darüber ein (Sonnenauf- und -untergang)
            ZStack {
                Backdrop(.night)
                Backdrop(.day).opacity(isDay ? 1 : 0).animation(Motion.ease(0.6), value: isDay)
            }
        } content: {
            header(prompt, isDay)
            progress(prompt.progress)
            StageView(state: state, prompt: prompt, step: now, set: set)
                .id("\(now.revision)-\(now.stage)")
                .transition(.identity)
                .enter(x: now.back ? -16 : 16, Motion.easeOut(0.28))
            bottomBar(now)
        }
        .overlay { if paused { PauseView { withAnimation(Motion.ease()) { paused = false } }.transition(.opacity) } }
        .sheet(isPresented: $help) {
            RoleInfoSheet(roles: state.rolesInGame, captain: state.settings.captainElection)
        }
        .sheet(isPresented: $admin, onDismiss: { if abort { model.endSession(to: .setup) } }) {
            AdminPanel(abort: $abort)
        }
        .onChange(of: paused, initial: true) { _, paused in ScreenAwake.set(.game, !paused) }
        .onDisappear { ScreenAwake.set(.game, false) }
    }

    private func set(_ change: (inout StepState) -> Void) {
        var next = current
        change(&next)
        step = next
    }

    private func header(_ prompt: Prompt, _ isDay: Bool) -> some View {
        HStack(spacing: 8) {
            Color.clear.frame(width: 44, height: 1)
            Text("\(isDay ? "☀️" : "🌙") \(prompt.phaseLabel)")
                .textCase(.uppercase)
                .font(.nunito(.black, TextSize.sub))
                .tracking(TextSize.sub * 0.06)
                .opacity(0.9)
                .id(prompt.phaseLabel)
                .transition(.identity)
                .enter(y: 4, Motion.easeOut(Motion.slow))
                .frame(maxWidth: .infinity)
            Button { admin = true } label: { LineIcon(.admin) }
                .buttonStyle(RoundGlassStyle())
                .accessibilityLabel("Erzähler-Menü öffnen")
        }
        .frame(minHeight: 52)
    }

    private func progress(_ value: Double) -> some View {
        GeometryReader { geo in
            Capsule()
                .fill(LinearGradient.glossYellow.shadow(.inner(color: .white.opacity(0.7), radius: 0, y: 1)))
                .shadow(color: Color(hex: 0xFFD21F, 0.6), radius: 5)
                .frame(width: geo.size.width * max(0.04, value))
                .animation(Motion.easeOut(Motion.slow), value: value)
        }
        .frame(height: 8)
        .background(.black.opacity(0.22), in: Capsule())
        .clipShape(Capsule())
        .padding(.horizontal, 4)
        .accessibilityElement()
        .accessibilityLabel("Fortschritt der Phase")
        .accessibilityValue("\(Int((value * 100).rounded())) %")
    }

    private func bottomBar(_ now: StepState) -> some View {
        let atStart = now.stage == .read && store.past.isEmpty
        return HStack {
            Button {
                switch now.stage {
                case .confirm: set { $0.stage = .pick; $0.back = true }
                case .pick: set { $0.stage = .read; $0.back = true }
                case .read: model.undo()
                }
            } label: {
                LineIcon(.back)
            }
            .buttonStyle(RoundGlassStyle(size: 52))
            .disabled(atStart)
            .opacity(atStart ? 0.35 : 1)
            .accessibilityLabel(now.stage == .read ? "Schritt zurück" : "Zurück")
            Spacer()
            Button { withAnimation(Motion.ease(0.25)) { paused = true } } label: {
                Icon(name: "pause", emoji: "⏸️", size: 84, shadow: (0.35, 5, 6))
            }
            .buttonStyle(ShrinkStyle(scale: 0.92))
            .accessibilityLabel("Pause")
            Spacer()
            Button { help = true } label: { LineIcon(.info) }
                .buttonStyle(RoundGlassStyle(size: 52))
                .accessibilityLabel("Rollenhilfe")
        }
        .padding(.top, 4)
    }
}

/// Inhalt des aktuellen Schritts: vorlesen, auswählen oder bestätigen
private struct StageView: View {
    typealias Step = GameScreen.StepState

    let state: GameState
    let prompt: Prompt
    let step: Step
    let set: ((inout Step) -> Void) -> Void

    @Environment(AppModel.self) private var model

    var body: some View {
        if case .players(let pick) = prompt.input, step.stage != .read {
            if step.stage == .pick {
                PickStage(state: state, prompt: prompt, pick: pick, picked: step.picked) { ids in
                    set { $0.picked = ids }
                } onDone: {
                    set { $0.stage = .confirm; $0.back = false }
                }
            } else {
                confirm
            }
        } else {
            ReadStage(prompt: prompt) {
                if case .players = prompt.input {
                    set { $0.stage = .pick; $0.back = false }
                } else {
                    model.perform { $0.submit(.next) }
                }
            } onOption: { id in
                model.perform { $0.submit(.option(id)) }
            }
        }
    }

    private var confirm: some View {
        StageScroll {
            Hero(prompt: prompt, compact: true)
            VStack(spacing: 12) {
                Icon(name: "haken", emoji: "✅", size: 64)
                Text(state.confirmText(step.picked))
                    .font(.nunito(.black, TextSize.title2))
                    .lineHeight(1.25, size: TextSize.title2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 20)
            .padding(.vertical, 24)
            .paper()
            .enter(scale: 0.85, Motion.spring())
            .accessibilityElement(children: .combine)
            VStack(spacing: 8) {
                Button("Bestätigen") {
                    Haptics.play(.medium)
                    model.perform { $0.submit(.players(step.picked)) }
                }
                .buttonStyle(.yellow)
                Button("Ändern") { set { $0.stage = .pick; $0.back = true } }
                    .buttonStyle(.ghost(block: true))
            }
        }
    }
}

/// Füllt mindestens die ganze Höhe, damit die Hauptfigur mittig steht und die Knöpfe unten bleiben
private struct StageScroll<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                VStack(spacing: 12) { content }
                    .padding(EdgeInsets(top: 12, leading: 16, bottom: 14, trailing: 16))
                    .frame(width: geo.size.width)
                    .frame(minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(.horizontal, -16)
    }
}

private struct Hero: View {
    let prompt: Prompt
    let compact: Bool
    @Environment(\.screenSize) private var screen

    var body: some View {
        VStack(spacing: 0) {
            Icon(
                name: prompt.icon, emoji: prompt.emoji,
                size: compact ? (screen.height * 0.12).clamped(72, 96) : (screen.height * 0.24).clamped(112, 190),
                shadow: (0.35, 11, 12)
            )
            .floating()
            Text(prompt.title)
                .font(.nunito(.black, compact ? TextSize.title1 : TextSize.large))
                .lineHeight(1.1, size: compact ? TextSize.title1 : TextSize.large)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .titleShadow()
                .padding(.top, 8)
                .accessibilityAddTraits(.isHeader)
            if let big = prompt.big {
                HStack(spacing: 12) {
                    Icon(name: big.icon, emoji: big.emoji, size: 56)
                    Text(big.label)
                        .font(.nunito(.black, TextSize.title2))
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)
                .paper()
                .padding(.top, 12)
                .enter(scale: 0.85, Motion.spring(0.35))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ReadStage: View {
    let prompt: Prompt
    let onNext: () -> Void
    let onOption: (String) -> Void

    var body: some View {
        let (sleep, text) = prompt.readParts
        StageScroll {
            Hero(prompt: prompt, compact: prompt.big != nil || prompt.read.utf16.count > 150)
            if let hint = prompt.hint { note(hint) }
            if sleep != nil || text != nil { readBox(sleep, text) }
            actions
        }
    }

    private func note(_ hint: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("Nur für dich")
                .textCase(.uppercase)
                .font(.nunito(.black, TextSize.tiny))
                .tracking(TextSize.tiny * 0.06)
                .foregroundStyle(Color.ink)
                .fixedSize()
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Color.sun, in: RoundedRectangle(cornerRadius: 6, style: .circular))
                .padding(.top, 2)
            Text(hint)
                .font(.nunito(.extraBold, TextSize.sub))
                .fixedSize(horizontal: false, vertical: true)
                .leading()
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 9)
        .glass(radius: 12, tone: .note)
        .accessibilityElement(children: .combine)
    }

    private func readBox(_ sleep: String?, _ text: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("📣 Vorlesen")
                .textCase(.uppercase)
                .font(.nunito(.black, TextSize.caption))
                .tracking(TextSize.caption * 0.08)
                .foregroundStyle(Color(hex: 0x1D5FC9))
                .padding(.bottom, 4)
            VStack(alignment: .leading, spacing: 8) {
                if let sleep {
                    Text(sleep)
                        .font(.nunito(.extraBold, TextSize.body))
                        .lineHeight(1.3, size: TextSize.body)
                        .foregroundStyle(Color.ink2)
                }
                if let text {
                    Text(text)
                        .font(.nunito(.extraBold, TextSize.title2))
                        .lineHeight(1.3, size: TextSize.title2)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .leading()
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .paper()
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var actions: some View {
        switch prompt.input {
        case .options(let options):
            VStack(spacing: 8) {
                ForEach(options) { option in
                    Button { onOption(option.id) } label: {
                        HStack(spacing: 12) {
                            Icon(name: option.icon, emoji: option.emoji, size: 36)
                            Text(option.label)
                                .font(.nunito(.black, TextSize.body))
                                .multilineTextAlignment(.leading)
                                .leading()
                        }
                        .padding(.horizontal, 17)
                        .frame(minHeight: 56)
                    }
                    .buttonStyle(OptionStyle(quiet: option.primary))
                }
            }
        case .next where prompt.kind == .gameOver:
            EmptyView()
        case .next:
            Button("Weiter", action: onNext).buttonStyle(.yellow)
        case .players:
            Button("Auswahl treffen", action: onNext).buttonStyle(.yellow)
        }
    }
}

/// Auswahlknopf: weiß, die „Nein“-Auswahl zurückhaltend aus Glas
private struct OptionStyle: ButtonStyle {
    let quiet: Bool

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 16, style: .circular)
        configuration.label
            .foregroundStyle(quiet ? .white : Color.ink)
            .background {
                if quiet {
                    Glass(radius: 16, tone: pressed ? .strong : .normal)
                } else {
                    ZStack {
                        shape.fill(.black.opacity(0.12)).offset(y: 4)
                            .shadow(color: .black.opacity(0.9), radius: 10, y: 10)
                        shape.fill(LinearGradient.vertical((.white, 0), (Color(hex: 0xEEF2FB), 1)))
                    }
                }
            }
            .contentShape(shape)
            .scaleEffect(pressed ? 0.98 : 1)
            .animation(pressed ? Motion.ease(0.1) : Motion.spring(), value: pressed)
    }
}

// MARK: - Spieler auswählen

private struct PickStage: View {
    let state: GameState
    let prompt: Prompt
    let pick: PlayerPick
    let picked: [String]
    let onPick: ([String]) -> Void
    let onDone: () -> Void

    @State private var noneChosen = false

    private var question: String {
        switch prompt.kind {
        case .cupid: "Wen hat Amor ausgewählt?"
        case .wildchild: "Wer ist das Vorbild?"
        case .seer: "Wen will die Seherin sehen?"
        case .fox: "Auf wen zeigt der Fuchs?"
        case .guardian: "Wen beschützt der Heiler?"
        case .wolves: "Wen haben die Werwölfe gewählt?"
        case .whitewolf: "Wen tötet der Weiße Werwolf?"
        case .witchPoison: "Wen vergiftet die Hexe?"
        case .captainElection: "Wer wird Hauptmann?"
        case .vote: "Wen hat das Dorf verurteilt?"
        case .hunter: "Wen erschießt der Jäger?"
        case .successor: "Wer wird neuer Hauptmann?"
        default: prompt.title
        }
    }

    private var isValid: Bool {
        (noneChosen && pick.noneLabel != nil) || (picked.count >= pick.min && picked.count <= pick.max)
    }

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Icon(name: prompt.icon, emoji: prompt.emoji, size: 36)
                    Text(question)
                        .font(.nunito(.black, TextSize.title2))
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(
                    pick.min > 1
                        ? "Tippe \(pick.min) Spieler an (\(picked.count)/\(pick.min))."
                        : "Tippe den Spieler an, auf den gezeigt wurde."
                )
                .font(.nunito(.bold, TextSize.sub))
                .opacity(0.85)
            }
            .multilineTextAlignment(.center)
            ScrollView {
                VStack(spacing: 8) {
                    LazyVGrid(columns: grid(minimum: 100), spacing: 8) {
                        ForEach(state.alivePlayers) { p in cell(p) }
                    }
                    if let label = pick.noneLabel { none(label) }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Lebende Spieler")
                .padding(EdgeInsets(top: 4, leading: 16, bottom: 8, trailing: 16))
            }
            .scrollBounceBehavior(.basedOnSize)
            .padding(.horizontal, -16)
            Button("Weiter", action: onDone).buttonStyle(.yellow).disabled(!isValid)
        }
        .padding(EdgeInsets(top: 12, leading: 0, bottom: 14, trailing: 0))
    }

    private func cell(_ p: Player) -> some View {
        let isOn = picked.contains(p.id)
        return Button { toggle(p.id) } label: {
            VStack(spacing: 2) {
                Text(p.name.prefix(1).uppercased())
                    .font(.nunito(.black, TextSize.sub))
                    .frame(width: 32, height: 32)
                    .background(isOn ? .black.opacity(0.12) : .white.opacity(0.25), in: Circle())
                    .accessibilityHidden(true)
                Text(p.name)
                    .font(.nunito(.black, TextSize.body))
                    .lineHeight(1.15, size: TextSize.body)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(9)
            .frame(maxWidth: .infinity, minHeight: 72)
            .overlay(alignment: .topTrailing) {
                if state.captain == p.id {
                    Text("🎖️").font(.system(size: 14)).padding(EdgeInsets(top: 4, leading: 0, bottom: 0, trailing: 6))
                        .accessibilityLabel("Hauptmann")
                }
            }
        }
        .buttonStyle(CellStyle(isOn: isOn))
        .disabled(!pick.candidates.contains(p.id))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func none(_ label: String) -> some View {
        Button {
            Haptics.play(.selection)
            noneChosen.toggle()
            onPick([])
        } label: {
            HStack(spacing: 8) {
                Icon(name: "verbot", emoji: "🚫", size: 32)
                Text(label).font(.nunito(.black, TextSize.body))
            }
            .padding(9)
            .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(CellStyle(isOn: noneChosen))
        .accessibilityAddTraits(noneChosen ? .isSelected : [])
    }

    private func toggle(_ id: String) {
        noneChosen = false
        if picked.contains(id) {
            onPick(picked.filter { $0 != id })
        } else if pick.max == 1 {
            onPick([id])
        } else if picked.count < pick.max {
            onPick(picked + [id])
        } else {
            return
        }
        Haptics.play(.selection)
    }
}

/// Kachel im Spieler-Raster
private struct CellStyle: ButtonStyle {
    let isOn: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let shape = RoundedRectangle(cornerRadius: 16, style: .circular)
        Group {
            if isOn {
                configuration.label.gloss(shape)
            } else {
                configuration.label.foregroundStyle(.white).glass(radius: 16, tone: pressed ? .strong : .normal)
            }
        }
        .contentShape(shape)
        .scaleEffect(pressed ? 0.95 : 1)
        .animation(pressed ? Motion.ease(0.12) : Motion.spring(), value: pressed)
        .keyframeAnimator(initialValue: 1.0, trigger: isOn) { view, scale in
            view.scaleEffect(scale)
        } keyframes: { _ in
            // Ausgewählt: kurz aufspringen
            CubicKeyframe(isOn && !reduceMotion ? 0.88 : 1, duration: 0.01)
            SpringKeyframe(1, duration: 0.25, spring: Spring(response: 0.18, dampingRatio: 0.55))
        }
        .opacity(isEnabled ? 1 : 0.35)
    }
}

// MARK: - Pause

private struct PauseView: View {
    let onResume: () -> Void

    var body: some View {
        ZStack {
            Color(hex: 0x0C163C)
            VStack(spacing: 20) {
                Icon(name: "sanduhr", emoji: "⏸️", size: 96, shadow: (0.4, 10, 10))
                Text("Pause").font(.nunito(.black, TextSize.large)).accessibilityAddTraits(.isHeader)
                Text("Der Spielstand ist gespeichert.").font(.nunito(.bold, TextSize.body)).opacity(0.8)
                Button(action: onResume) {
                    Icon(name: "play", emoji: "▶️", size: 84, shadow: (0.35, 8, 8))
                }
                .buttonStyle(ShrinkStyle(scale: 0.92))
                .accessibilityLabel("Weiterspielen")
            }
            .multilineTextAlignment(.center)
            .padding(24)
        }
        .ignoresSafeArea()
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
    }
}

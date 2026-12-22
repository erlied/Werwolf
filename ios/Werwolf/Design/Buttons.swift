import SwiftUI

extension EnvironmentValues {
    /// Der umgebende Knopf wird gerade gedrückt (für den Schalter)
    @Entry var isPressed = false
    /// Deckende Knöpfe auf weißem Grund (im Dialog)
    @Entry var onPaper = false
}

private extension View {
    /// Schnell hinein, federnd zurück
    func press(_ pressed: Bool, _ release: Animation = Motion.spring()) -> some View {
        animation(pressed ? Motion.ease(0.1) : release, value: pressed)
    }
}

/// Hauptknopf (gelb) und Nebenknopf (Glas)
struct PillStyle: ButtonStyle {
    enum Kind { case yellow, ghost }

    var kind = Kind.yellow
    var size = TextSize.title3
    var minHeight: CGFloat = 56
    var padding: CGFloat = 24
    var block = false

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.onPaper) private var onPaper
    @Environment(\.onGreen) private var onGreen

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let label = configuration.label
            .font(.nunito(.black, size))
            .tracking(size * 0.01)
            .multilineTextAlignment(.center)
            .padding(.horizontal, padding)
            .frame(maxWidth: block ? .infinity : nil, minHeight: minHeight)
            .contentShape(Capsule())
        switch kind {
        case .yellow where isEnabled:
            label
                .gloss(Capsule(), pressed: pressed)
                .offset(y: pressed ? 3 : 0)
                .press(pressed, Motion.snappy())
        case .yellow:
            label
                .foregroundStyle(onGreen ? Color.greenInk.opacity(0.55) : .white.opacity(0.75))
                .background {
                    Capsule().fill(LinearGradient.vertical((.white.opacity(0.28), 0), (.white.opacity(0.16), 1)))
                }
        case .ghost:
            label
                .foregroundStyle(onPaper ? AnyShapeStyle(Color.ink) : AnyShapeStyle(.foreground))
                .background {
                    if onPaper {
                        Capsule().fill(Color(hex: pressed ? 0xE2E5EA : 0xEEF0F3))
                            .overlay { Capsule().strokeBorder(.white.opacity(0.2)) }
                            .shadow(color: .black.opacity(0.18), radius: 12, y: 8)
                    } else {
                        Glass(tone: pressed ? .strong : .normal)
                    }
                }
                .scaleEffect(pressed ? 0.97 : 1)
                .opacity(isEnabled ? 1 : 0.45)
                .press(pressed)
        }
    }
}

extension EnvironmentValues {
    @Entry var onGreen = false
}

extension ButtonStyle where Self == PillStyle {
    static var yellow: PillStyle { PillStyle(block: true) }
    static func yellowSmall(block: Bool = false) -> PillStyle {
        PillStyle(size: TextSize.body, minHeight: 44, padding: 16, block: block)
    }
    static func ghost(block: Bool = false) -> PillStyle {
        PillStyle(kind: .ghost, size: TextSize.body, minHeight: 44, padding: 16, block: block)
    }
    /// Knöpfe im Erzähler-Menü
    static func admin(minHeight: CGFloat) -> PillStyle {
        PillStyle(kind: .ghost, size: TextSize.sub, minHeight: minHeight, padding: 12, block: true)
    }
}

/// Runder Glasknopf mit Linien-Icon
struct RoundGlassStyle: ButtonStyle {
    enum Fill { case glass, green, clear }

    var size: CGFloat = 44
    var fill = Fill.glass
    var scale: CGFloat = 0.92

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .frame(width: size, height: size)
            .background {
                switch fill {
                case .glass: Glass(tone: pressed ? .strong : .normal)
                case .clear: Color.clear
                case .green:
                    Glass().overlay { Circle().fill(Color.greenInk.opacity(0.1)) }
                }
            }
            .contentShape(Circle())
            .scaleEffect(pressed ? scale : 1)
            .press(pressed)
    }
}

/// Listenzeile: hellt beim Drücken auf
struct RowStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .environment(\.isPressed, pressed)
            .background {
                LinearGradient.vertical((.white.opacity(0.24), 0), (.white.opacity(0.1), 1)).opacity(pressed ? 1 : 0)
            }
            .contentShape(Rectangle())
            .scaleEffect(pressed ? 0.98 : 1)
            .press(pressed)
    }
}

/// Schrumpft beim Drücken, sonst ohne eigenes Aussehen
struct ShrinkStyle: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .environment(\.isPressed, configuration.isPressed)
            .scaleEffect(configuration.isPressed ? scale : 1)
            .press(configuration.isPressed)
    }
}

/// Schalter wie bei iOS: Der Knopf wird beim Drücken breiter. Bedient wird er über den umgebenden Button.
struct Switch: View {
    let isOn: Bool
    @Environment(\.isPressed) private var isPressed

    var body: some View {
        Capsule()
            .fill(.white.opacity(0.25))
            .overlay {
                Capsule()
                    .fill(LinearGradient.vertical((Color(hex: 0x4CD964), 0), (Color(hex: 0x2FB24C), 1)))
                    .opacity(isOn ? 1 : 0)
            }
            .frame(width: 51, height: 31)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.25), radius: 2, y: 2)
                    .frame(width: isPressed ? 33 : 27, height: 27)
                    .padding(2)
            }
            .animation(Motion.snappy(), value: isOn)
            .animation(isPressed ? Motion.easeOut(0.2) : Motion.snappy(), value: isPressed)
    }
}

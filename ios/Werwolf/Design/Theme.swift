import SwiftUI

// Farben, Schrift und Abstände der App

extension Color {
    init(hex: UInt32, _ opacity: Double = 1) {
        self.init(
            .sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    static let petrol = Color(hex: 0x0E3F4C)
    static let petrol3 = Color(hex: 0x1D6A79)
    static let greenInk = Color(hex: 0x10351C)
    static let sun = Color(hex: 0xFFCD1F)
    static let ink = Color(hex: 0x1B1B1F)
    static let ink2 = Color(hex: 0x4A4A55)
}

extension ShapeStyle where Self == LinearGradient {
    /// Glänzendes Gelb der Hauptknöpfe
    static var glossYellow: LinearGradient {
        .vertical((Color(hex: 0xFFE873), 0), (Color(hex: 0xFFD21F), 0.52), (Color(hex: 0xF6B900), 1))
    }
    /// Weiße Karten mit leichtem Verlauf
    static var paper: LinearGradient { .vertical((.white, 0), (Color(hex: 0xF3F6FD), 1)) }
}

extension LinearGradient {
    static func vertical(_ stops: (Color, CGFloat)...) -> LinearGradient {
        LinearGradient(
            stops: stops.map { Gradient.Stop(color: $0.0, location: $0.1) }, startPoint: .top, endPoint: .bottom)
    }
}

/// Schriftgrößen (iOS-Skala)
enum TextSize {
    static let tiny: CGFloat = 11
    static let caption: CGFloat = 13
    static let sub: CGFloat = 15
    static let body: CGFloat = 17
    static let title3: CGFloat = 20
    static let title2: CGFloat = 22
    static let title1: CGFloat = 28
    static let large: CGFloat = 34
}

extension Font {
    enum Nunito: String {
        case bold = "Nunito-Bold"
        case extraBold = "Nunito-ExtraBold"
        case black = "Nunito-Black"
    }

    /// Nunito; folgt der iOS-Textgröße
    static func nunito(_ weight: Nunito, _ size: CGFloat) -> Font {
        .custom(weight.rawValue, size: size, relativeTo: .body)
    }
}

/// Engere Zeilen als Nunito von sich aus hat (1,364 × Schriftgröße), Schrift bleibt mittig in der Zeile
private struct LineHeight: ViewModifier {
    static let natural: CGFloat = 1.364

    let multiple: CGFloat
    @ScaledMetric var size: CGFloat

    init(multiple: CGFloat, size: CGFloat) {
        self.multiple = multiple
        _size = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }

    func body(content: Content) -> some View {
        content
            .environment(\._lineHeightMultiple, multiple / Self.natural)
            .offset(y: (Self.natural - multiple) * size / 2)
    }
}

extension View {
    func lineHeight(_ multiple: CGFloat, size: CGFloat) -> some View {
        modifier(LineHeight(multiple: multiple, size: size))
    }
}

// MARK: - Bewegung

/// Gemeinsame Kurven und Dauern
enum Motion {
    static let fast = 0.2
    static let normal = 0.3
    static let slow = 0.4

    static func easeOut(_ duration: Double = normal) -> Animation {
        .timingCurve(0.22, 1, 0.36, 1, duration: duration)
    }
    static func easeIn(_ duration: Double = normal) -> Animation {
        .timingCurve(0.4, 0, 0.7, 0.2, duration: duration)
    }
    static func ease(_ duration: Double = fast) -> Animation {
        .timingCurve(0.25, 0.1, 0.25, 1, duration: duration)
    }
    /// federnd
    static func spring(_ duration: Double = normal) -> Animation {
        .spring(response: duration * 0.61, dampingFraction: 0.55)
    }
    /// kaum Überschwingen
    static func snappy(_ duration: Double = normal) -> Animation {
        .spring(response: duration * 0.73, dampingFraction: 0.78)
    }

    /// Für Bildschirmtests: nichts schwebt dauerhaft
    static let still = ProcessInfo.processInfo.environment["WERWOLF_STILL"] == "1"
}

/// Einblenden beim Erscheinen: Versatz, Größe und Deckkraft. „Bewegung reduzieren“ blendet nur über.
private struct Enter: ViewModifier {
    let offset: CGSize
    let scale: CGFloat
    let animation: Animation
    let delay: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || reduceMotion ? 1 : scale)
            .offset(shown || reduceMotion ? .zero : offset)
            .opacity(shown ? 1 : 0)
            .onAppear {
                withAnimation(reduceMotion ? Motion.ease() : animation.delay(delay)) { shown = true }
            }
    }
}

extension View {
    func enter(
        x: CGFloat = 0, y: CGFloat = 0, scale: CGFloat = 1, _ animation: Animation = Motion.easeOut(), delay: Double = 0
    ) -> some View {
        modifier(Enter(offset: CGSize(width: x, height: y), scale: scale, animation: animation, delay: delay))
    }

    /// Schwebt sanft auf und ab
    func floating() -> some View { modifier(Floating(distance: 8, half: 2)) }
    /// Kleiner Schubs nach oben, immer wieder
    func nudging() -> some View { modifier(Floating(distance: 6, half: 0.7)) }
}

private struct Floating: ViewModifier {
    let distance: CGFloat
    let half: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        if reduceMotion || Motion.still {
            content
        } else {
            content.phaseAnimator([0, -distance]) { $0.offset(y: $1) } animation: { _ in .easeInOut(duration: half) }
        }
    }
}

// MARK: - Bildschirmgröße

extension EnvironmentValues {
    /// ganzer Bildschirm samt Rändern
    @Entry var screenSize = CGSize(width: 402, height: 874)
}

extension CGFloat {
    func clamped(_ low: CGFloat, _ high: CGFloat) -> CGFloat { Swift.min(high, Swift.max(low, self)) }
}

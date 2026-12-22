import SwiftUI

/// Hintergründe mit Licht: weiche Ellipsen über einem senkrechten Verlauf, nachts mit Sternen
struct Backdrop: View {
    enum Kind { case petrol, green, night, day }

    let kind: Kind

    init(_ kind: Kind) { self.kind = kind }

    var body: some View {
        Canvas { context, size in
            let sky = kind.sky
            context.fill(
                Path(CGRect(origin: .zero, size: size)),
                with: .linearGradient(
                    Gradient(stops: sky.base.map { .init(color: Color(hex: $0.0), location: $0.1) }),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            for glow in sky.glows.reversed() {
                context.drawLayer { layer in
                    layer.translateBy(x: glow.x * size.width, y: glow.y * size.height)
                    layer.scaleBy(x: glow.rx * size.width, y: glow.ry * size.height)
                    layer.fill(
                        Path(CGRect(x: -20, y: -20, width: 40, height: 40)),
                        with: .radialGradient(
                            Gradient(stops: [
                                .init(color: glow.color, location: 0),
                                .init(color: glow.color.opacity(0), location: glow.end),
                            ]),
                            center: .zero, startRadius: 0, endRadius: 1))
                }
            }
            for star in sky.stars {
                let r = star.r / 2
                let rect = CGRect(x: star.x * size.width - r, y: star.y * size.height - r, width: 2 * r, height: 2 * r)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(star.alpha)))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Sky {
    struct Glow { let x, y, rx, ry: CGFloat; let color: Color; let end: CGFloat }
    struct Star { let x, y, r: CGFloat; let alpha: Double }

    let base: [(UInt32, CGFloat)]
    let glows: [Glow]
    var stars: [Star] = []
}

private extension Backdrop.Kind {
    var sky: Sky {
        switch self {
        case .petrol:
            Sky(
                base: [(0x0F4A59, 0), (0x0B3341, 1)],
                glows: [
                    .init(x: 0.1, y: -0.08, rx: 1.2, ry: 0.55, color: Color(hex: 0x38AABA, 0.55), end: 0.6),
                    .init(x: 1.1, y: 1.05, rx: 0.9, ry: 0.5, color: Color(hex: 0x106E80, 0.6), end: 0.65),
                ])
        case .green:
            Sky(
                base: [(0xA8E394, 0), (0x82CF6E, 1)],
                glows: [
                    .init(x: 0.5, y: -0.05, rx: 1.1, ry: 0.55, color: Color(hex: 0xD8F7C9), end: 0.65),
                    .init(x: 1, y: 1, rx: 0.8, ry: 0.5, color: Color(hex: 0x3CA046, 0.35), end: 0.7),
                ])
        case .night:
            Sky(
                base: [(0x121F57, 0), (0x1B3994, 0.55), (0x2346A8, 1)],
                glows: [
                    .init(x: 0.5, y: 0, rx: 0.9, ry: 0.45, color: Color(hex: 0x6280FF, 0.55), end: 0.7),
                    .init(x: 0, y: 1, rx: 0.8, ry: 0.4, color: Color(hex: 0x7846DC, 0.35), end: 0.7),
                ],
                stars: [
                    .init(x: 0.12, y: 0.18, r: 1.6, alpha: 0.9), .init(x: 0.78, y: 0.09, r: 1.2, alpha: 0.8),
                    .init(x: 0.88, y: 0.34, r: 1.4, alpha: 0.7), .init(x: 0.3, y: 0.42, r: 1.2, alpha: 0.55),
                    .init(x: 0.62, y: 0.26, r: 1.6, alpha: 0.75),
                ])
        case .day:
            Sky(
                base: [(0x1C5CC4, 0), (0x2366D1, 0.5), (0x2A6FD9, 1)],
                glows: [
                    .init(x: 0.88, y: -0.04, rx: 0.7, ry: 0.38, color: Color(hex: 0xFFE26E, 0.55), end: 0.7),
                    .init(x: 0, y: 1, rx: 0.9, ry: 0.5, color: Color(hex: 0x1446AA, 0.55), end: 0.7),
                ])
        }
    }
}

extension Backdrop.Kind {
    /// Glas verstärkt die Sättigung dessen, was dahinter liegt, um die Hälfte. Die Hintergründe sind
    /// so weich, dass ein fester Farbton dafür genügt.
    var glassTint: Color {
        switch self {
        case .petrol: Color(hex: 0x004962, 0.5)
        case .green: Color(hex: 0x67EF3F, 0.5)
        case .night: Color(hex: 0x0039EE, 0.5)
        case .day: Color(hex: 0x006CFF, 0.7)
        }
    }
}

extension EnvironmentValues {
    /// Hintergrund, auf dem gerade gezeichnet wird
    @Entry var backdrop = Backdrop.Kind.petrol
    /// Glas auf Glas kräftigt die Farbe nicht noch einmal
    @Entry var insideGlass = false
}

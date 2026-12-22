import SwiftUI

/// Glasfläche: heller Verlauf, feiner Rand, Lichtkante oben und weicher Schatten nur außerhalb der Fläche
struct Glass: View {
    enum Tone { case normal, strong, note }

    var radius: CGFloat = .infinity
    var tone = Tone.normal
    /// Kräftigt die Farbe des Hintergrunds hinter dem Glas
    var tinted = true

    /// Platz für den Schatten rund um die Fläche
    private static let margin: CGFloat = 40

    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.backdrop) private var backdrop
    @Environment(\.insideGlass) private var nested

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: Self.margin, dy: Self.margin)
            guard rect.width > 0, rect.height > 0 else { return }
            let shape = Self.outline(rect, radius)
            context.drawLayer { layer in
                layer.clip(to: shape, options: .inverse)
                layer.addFilter(.shadow(color: .black.opacity(0.18), radius: 12, y: 8))
                layer.fill(shape, with: .color(.black))
            }
            if solid {
                context.fill(shape, with: .color(Color(hex: 0x081E28, 0.65)))
            } else {
                if tinted && !nested { context.fill(shape, with: .color(backdrop.glassTint)) }
                let (top, bottom) = colors
                context.fill(
                    shape,
                    with: .linearGradient(
                        Gradient(colors: [top, bottom]), startPoint: CGPoint(x: 0, y: rect.minY),
                        endPoint: CGPoint(x: 0, y: rect.maxY)))
            }
            // Lichtkante: 1 pt unter dem oberen Rand
            let inner = Self.outline(rect.insetBy(dx: 1, dy: 1), radius - 1)
            context.drawLayer { layer in
                layer.clip(to: inner)
                layer.clip(to: inner.offsetBy(dx: 0, dy: 1), options: .inverse)
                layer.fill(inner, with: .color(.white.opacity(0.28)))
            }
            context.stroke(
                Self.outline(rect.insetBy(dx: 0.5, dy: 0.5), radius - 0.5),
                with: .color(.white.opacity(tone == .note ? 0.12 : 0.2)), lineWidth: 1)
        }
        .padding(-Self.margin)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var colors: (Color, Color) {
        switch tone {
        case .normal: (.white.opacity(0.17), .white.opacity(0.06))
        case .strong: (.white.opacity(0.24), .white.opacity(0.1))
        case .note: (.black.opacity(0.28), .black.opacity(0.18))
        }
    }

    private static func outline(_ rect: CGRect, _ radius: CGFloat) -> Path {
        let r = max(0, min(radius, min(rect.width, rect.height) / 2))
        return Path(roundedRect: rect, cornerRadius: r, style: .circular)
    }
}

extension View {
    func glass(radius: CGFloat = .infinity, tone: Glass.Tone = .normal) -> some View {
        background(Glass(radius: radius, tone: tone))
    }

    /// Weiße Karte mit Tiefe
    func paper(radius: CGFloat = 24) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius, style: .circular)
                .fill(.paper)
                .shadow(color: .black.opacity(0.25), radius: 18, y: 16)
        }
        .foregroundStyle(Color.ink)
    }

    /// Glänzend gelbe Fläche mit Kante
    func gloss(_ shape: some Shape, pressed: Bool = false) -> some View {
        background {
            ZStack {
                shape.fill(Color(hex: 0xC48A00))
                    .shadow(
                        color: .black.opacity(pressed ? 0.22 : 0.25), radius: pressed ? 6 : 11, y: pressed ? 4 : 7)
                    .offset(y: pressed ? 2 : 5)
                shape.fill(
                    LinearGradient.glossYellow
                        .shadow(.inner(color: Color(hex: 0xA06400, pressed ? 0 : 0.18), radius: 0, y: -3))
                        .shadow(.inner(color: .white.opacity(pressed ? 0.6 : 0.7), radius: 0, y: 2)))
            }
        }
        .foregroundStyle(Color.ink)
    }
}

/// Feine Trennlinie zwischen Zeilen
struct Line: View {
    var body: some View {
        Rectangle().fill(.white.opacity(0.12)).frame(height: 1).accessibilityHidden(true)
    }
}

/// Glas-Gruppe für Listenzeilen
struct Panel<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity)
            .padding(1)
            .environment(\.insideGlass, true)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .circular))
            .glass(radius: 20)
            .multilineTextAlignment(.leading)
    }
}

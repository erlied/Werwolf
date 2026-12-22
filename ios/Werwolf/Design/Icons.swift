import SwiftUI

/// Bild-Icon zu einem Schlüssel, sonst das Emoji. Rein dekorativ.
struct Icon: View {
    let name: String?
    var emoji = ""
    let size: CGFloat
    /// Schlagschatten: Deckkraft, Weichheit, Versatz
    var shadow: (opacity: Double, radius: CGFloat, y: CGFloat)?

    var body: some View {
        Group {
            if let name, UIImage(named: name) != nil {
                Image(name).resizable().interpolation(.high).scaledToFit()
            } else {
                Text(emoji).font(.system(size: size * 0.82))
            }
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(shadow?.opacity ?? 0), radius: shadow?.radius ?? 0, y: shadow?.y ?? 0)
        .accessibilityHidden(true)
    }

    /// Icon am Zeilenanfang
    static func row(_ name: String, emoji: String = "", size: CGFloat = 44) -> Icon {
        Icon(name: name, emoji: emoji, size: size, shadow: (0.25, 2, 3))
    }
}

/// Einfache Linien-Icons, gezeichnet auf einem Raster von 24 × 24
struct LineIcon: View {
    enum Kind { case back, info, admin, grip, up, trash }

    let kind: Kind
    var size: CGFloat = 24

    init(_ kind: Kind, size: CGFloat = 24) {
        self.kind = kind
        self.size = size
    }

    var body: some View {
        let scale = size / 24
        kind.path
            .applying(CGAffineTransform(scaleX: scale, y: scale))
            .stroke(style: StrokeStyle(lineWidth: kind.width * scale, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

private extension LineIcon.Kind {
    var width: CGFloat {
        switch self {
        case .grip: 2.4
        case .trash: 2.2
        default: 2.6
        }
    }

    var path: Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
        var path = Path()
        switch self {
        case .back: path.addLines([p(15, 5), p(8, 12), p(15, 19)])
        case .up: path.addLines([p(6, 14), p(12, 8), p(18, 14)])
        case .grip:
            for y: CGFloat in [8, 12, 16] { path.addLines([p(5, y), p(19, y)]) }
        case .info:
            path.addEllipse(in: CGRect(x: 2.5, y: 2.5, width: 19, height: 19))
            path.addLines([p(12, 11), p(12, 17)])
            path.addLines([p(12, 7.1), p(12, 7.4)])
        case .trash:
            path.addLines([p(4, 7), p(20, 7)])
            path.addLines([p(9, 7), p(9, 4.5), p(15, 4.5), p(15, 7)])
            path.addLines([p(6.5, 7), p(7.5, 20), p(16.5, 20), p(17.5, 7)])
        case .admin:
            path.move(to: p(12, 3))
            path.addLine(to: p(19.5, 6))
            path.addLine(to: p(19.5, 11.5))
            path.addCurve(to: p(12, 21), control1: p(19.5, 16.1), control2: p(16.3, 19.8))
            path.addCurve(to: p(4.5, 11.5), control1: p(7.7, 19.8), control2: p(4.5, 16.1))
            path.addLine(to: p(4.5, 6))
            path.closeSubpath()
            path.addLines([p(9, 12), p(11, 14), p(15, 10)])
        }
        return path
    }
}

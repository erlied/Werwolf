import SwiftUI

/// Abschnittstitel in Großbuchstaben
struct SectionTitle: View {
    let text: String
    var top: CGFloat = 24

    init(_ text: String, top: CGFloat = 24) {
        self.text = text
        self.top = top
    }

    var body: some View {
        Text(text)
            .textCase(.uppercase)
            .font(.nunito(.black, TextSize.sub))
            .tracking(TextSize.sub * 0.06)
            .opacity(0.75)
            .fullWidth()
            .padding(EdgeInsets(top: top, leading: 4, bottom: 8, trailing: 0))
            .accessibilityAddTraits(.isHeader)
    }
}

/// Erklärender Text unter einem Bereich
struct Hint: View {
    let text: String
    var top: CGFloat = 8

    init(_ text: String, top: CGFloat = 8) {
        self.text = text
        self.top = top
    }

    var body: some View {
        Text(text)
            .font(.nunito(.bold, TextSize.sub))
            .opacity(0.8)
            .fixedSize(horizontal: false, vertical: true)
            .fullWidth()
            .padding(EdgeInsets(top: top, leading: 4, bottom: 0, trailing: 4))
    }
}

/// Gelber bzw. grüner Hinweis zur Auswahl
struct Notice: View {
    let ok: Bool
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(ok ? "✅" : "⚠️").accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
                .fullWidth()
        }
        .font(.nunito(.extraBold, TextSize.sub))
        .foregroundStyle(Color(hex: ok ? 0x124A1B : 0x5A3B00))
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(hex: ok ? 0xC9F2C0 : 0xFFE08A), in: RoundedRectangle(cornerRadius: 12, style: .circular))
        .accessibilityElement(children: .combine)
    }
}

/// Zahl, die beim Wechsel rollt
struct RollNumber: View {
    let value: Int

    var body: some View {
        Text(verbatim: "\(value)")
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(value)))
            .animation(Motion.snappy(0.25), value: value)
    }
}

/// Weiche Schrift-Schatten der großen Titel
extension View {
    func titleShadow() -> some View {
        shadow(color: .black.opacity(0.15), radius: 0, y: 2).shadow(color: .black.opacity(0.25), radius: 9, y: 6)
    }
}

/// Volle Breite, ausgerichtet wie der Text der Umgebung (links oder mittig)
private struct FullWidth: ViewModifier {
    @Environment(\.multilineTextAlignment) private var alignment

    func body(content: Content) -> some View {
        content.frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
    }
}

extension View {
    func fullWidth() -> some View { modifier(FullWidth()) }
}

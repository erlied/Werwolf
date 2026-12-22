import SwiftUI
import UIKit

/// Eingabefeld für Namen. „Fertig“ fügt hinzu und lässt die Tastatur für den nächsten Namen offen –
/// das `TextField` von SwiftUI schließt sie dabei immer kurz.
struct NameField: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let placeholder: String
    let maxLength: Int
    /// true = hinzugefügt, Tastatur bleibt offen
    let onSubmit: () -> Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UITextField {
        let field = UITextField()
        let font = UIFont(name: Font.Nunito.extraBold.rawValue, size: TextSize.body) ?? .boldSystemFont(ofSize: 17)
        field.font = UIFontMetrics(forTextStyle: .body).scaledFont(for: font)
        field.adjustsFontForContentSizeCategory = true
        field.attributedPlaceholder = NSAttributedString(
            string: placeholder, attributes: [.foregroundColor: UIColor(Color(hex: 0x5B6270))])
        field.textColor = UIColor(Color.ink)
        field.tintColor = UIColor(Color(hex: 0x2366D1))
        field.autocapitalizationType = .words
        field.autocorrectionType = .no
        field.returnKeyType = .done
        field.accessibilityLabel = "Neuer Spielername"
        field.delegate = context.coordinator
        field.addTarget(context.coordinator, action: #selector(Coordinator.changed), for: .editingChanged)
        field.setContentHuggingPriority(.required, for: .vertical)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }

    func updateUIView(_ field: UITextField, context: Context) {
        context.coordinator.parent = self
        if field.text != text { field.text = text }
    }

    @MainActor
    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: NameField

        init(_ parent: NameField) { self.parent = parent }

        @objc func changed(_ field: UITextField) {
            // Umlaute und Emojis, die gerade noch zusammengesetzt werden, nicht abschneiden
            if field.markedTextRange == nil, let text = field.text, text.utf16.count > parent.maxLength {
                field.text = text.limited(to: parent.maxLength)
            }
            parent.text = field.text ?? ""
        }

        func textFieldShouldReturn(_ field: UITextField) -> Bool {
            if !parent.onSubmit() { field.resignFirstResponder() }
            return false
        }

        func textFieldDidBeginEditing(_ field: UITextField) { parent.isFocused = true }
        func textFieldDidEndEditing(_ field: UITextField) { parent.isFocused = false }
    }
}

private extension String {
    /// Höchstens so viele UTF-16-Einheiten, ohne ein Zeichen zu zerteilen
    func limited(to count: Int) -> String {
        var out = ""
        for c in self {
            if out.utf16.count + c.utf16.count > count { break }
            out.append(c)
        }
        return out
    }
}

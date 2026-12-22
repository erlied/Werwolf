import UIKit
import WerwolfKit

/// Erkennt „zwei Finger, dreimal tippen“ irgendwo in der App, ohne andere Gesten zu stören
final class TwoFingerTapRecognizer: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private var pattern = TwoFingerTripleTap()
    private let onTrigger: () -> Void

    init(onTrigger: @escaping () -> Void) {
        self.onTrigger = onTrigger
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        pattern.touchesBegan(count: down(event).count, at: event.timestamp)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        lift(event)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        lift(event)
    }

    private func lift(_ event: UIEvent) {
        let remaining = down(event).count
        let matched = pattern.touchesEnded(remaining: remaining, at: event.timestamp)
        // nie „erkannt“ melden: nur zuhören und für die nächste Berührung bereit sein
        if remaining == 0 { state = .failed }
        if matched { onTrigger() }
    }

    private func down(_ event: UIEvent) -> [UITouch] {
        (event.allTouches ?? []).filter { $0.phase != .ended && $0.phase != .cancelled }
    }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    func gestureRecognizer(
        _ recognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool { true }
}

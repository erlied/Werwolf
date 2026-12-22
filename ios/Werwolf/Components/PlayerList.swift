import SwiftUI
import UIKit
import WerwolfKit

/// Spielerliste mit Schalter, Löschen und Sortieren am Griff
struct PlayerList: View {
    let onDelete: (RosterPlayer) -> Void

    @Environment(AppModel.self) private var model
    @State private var drag: Drag?
    @State private var rowHeight: CGFloat = 57

    private struct Drag {
        let id: String
        let from: Int
        var distance: CGFloat = 0
        var to: Int
    }

    var body: some View {
        let players = model.roster.players
        ForEach(players) { p in
            let index = players.firstIndex(of: p) ?? 0
            let lifted = drag?.id == p.id
            PlayerRow(player: p, seat: seat(of: index), first: index == 0, lifted: lifted, onDelete: { onDelete(p) }) { phase in
                dragged(p, index, phase)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowHeight = $0 }
            .offset(y: offset(index, lifted))
            .animation(lifted ? nil : Motion.snappy(), value: drag?.to)
            .zIndex(lifted ? 1 : 0)
            .transition(
                .asymmetric(insertion: .offset(y: -10).combined(with: .opacity), removal: .opacity))
            .accessibilityAction(named: "Nach oben") { move(index, index - 1) }
            .accessibilityAction(named: "Nach unten") { move(index, index + 1) }
        }
    }

    private func seat(of index: Int) -> Int? {
        let players = model.roster.players
        guard players[index].active else { return nil }
        return players[...index].count(where: \.active)
    }

    /// Nachbarn weichen der gezogenen Zeile aus
    private func offset(_ index: Int, _ lifted: Bool) -> CGFloat {
        guard let drag else { return 0 }
        if lifted { return drag.distance }
        if index > drag.from && index <= drag.to { return -rowHeight }
        if index < drag.from && index >= drag.to { return rowHeight }
        return 0
    }

    private func dragged(_ p: RosterPlayer, _ index: Int, _ phase: DragHandle.Phase) {
        switch phase {
        case .began:
            Haptics.play(.light)
            withAnimation(Motion.spring()) { drag = Drag(id: p.id, from: index, to: index) }
        case .moved(let distance):
            guard var d = drag, d.id == p.id else { return }
            d.distance = distance
            let steps = Int((distance / rowHeight).rounded())
            d.to = min(model.roster.players.count - 1, max(0, d.from + steps))
            drag = d
        case .ended:
            guard let d = drag, d.id == p.id else { return }
            withAnimation(Motion.snappy()) {
                drag = nil
                move(d.from, d.to)
            }
        }
    }

    private func move(_ from: Int, _ to: Int) {
        guard from != to, model.roster.players.indices.contains(to) else { return }
        var players = model.roster.players
        players.insert(players.remove(at: from), at: to)
        model.roster.players = players
    }
}

private struct PlayerRow: View {
    let player: RosterPlayer
    let seat: Int?
    let first: Bool
    let lifted: Bool
    let onDelete: () -> Void
    let onDrag: (DragHandle.Phase) -> Void

    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 4) {
            LineIcon(.grip, size: 20)
                .opacity(0.6)
                .frame(width: 44, height: 56)
                .overlay { DragHandle(onChange: onDrag) }
                .accessibilityElement()
                .accessibilityLabel("\(player.name) verschieben")
            Text(seat.map(String.init) ?? "–")
                .font(.nunito(.bold, TextSize.caption))
                .opacity(0.6)
                .frame(width: 24, alignment: .trailing)
            Text(player.name)
                .font(.nunito(.extraBold, TextSize.body))
                .strikethrough(!player.active)
                .opacity(player.active ? 1 : 0.45)
                .lineLimit(1)
                .leading()
                .padding(.leading, 8)
            Button {
                Haptics.play(.selection)
                guard let i = model.roster.players.firstIndex(where: { $0.id == player.id }) else { return }
                model.roster.players[i].active.toggle()
            } label: {
                VStack(spacing: 3) {
                    Switch(isOn: player.active)
                    Text(state).font(.nunito(.extraBold, TextSize.tiny)).lineHeight(1, size: TextSize.tiny).opacity(0.7)
                }
                .frame(minWidth: 64, minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(ShrinkStyle(scale: 1))
            .switchTraits("\(player.name) \(state)", isOn: player.active)
            Button(action: onDelete) { LineIcon(.trash) }
                .buttonStyle(RoundGlassStyle(fill: .clear))
                .accessibilityLabel("\(player.name) löschen")
        }
        .padding(.trailing, 4)
        .frame(minHeight: 57)
        .overlay(alignment: .top) { Line().opacity(lifted || first ? 0 : 1) }
        .background {
            RoundedRectangle(cornerRadius: 12, style: .circular)
                .fill(Color.petrol3)
                .shadow(color: .black.opacity(0.3), radius: 14, y: 10)
                .opacity(lifted ? 1 : 0)
        }
        .scaleEffect(lifted ? 1.03 : 1)
    }

    private var state: String { player.active ? "spielt mit" : "setzt aus" }
}

/// Griff zum Verschieben: greift sofort, hält das Scrollen an und scrollt am Rand von selbst weiter
struct DragHandle: UIViewRepresentable {
    enum Phase {
        case began, ended
        case moved(CGFloat)
    }

    let onChange: (Phase) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        let press = UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handle))
        press.minimumPressDuration = 0
        press.allowableMovement = .greatestFiniteMagnitude
        view.addGestureRecognizer(press)
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.onChange = onChange
    }

    @MainActor
    final class Coordinator: NSObject {
        var onChange: (Phase) -> Void = { _ in }
        private weak var scroll: UIScrollView?
        private var link: CADisplayLink?
        /// Startpunkt im Inhalt und letzter Punkt im sichtbaren Bereich
        private var start: CGFloat = 0
        private var finger: CGFloat = 0

        @objc func handle(_ press: UILongPressGestureRecognizer) {
            switch press.state {
            case .began:
                scroll = sequence(first: press.view, next: { $0?.superview }).lazy.compactMap { $0 as? UIScrollView }.first
                finger = location(press)
                start = finger + (scroll?.contentOffset.y ?? 0)
                onChange(.began)
                let link = CADisplayLink(target: self, selector: #selector(tick))
                link.add(to: .main, forMode: .common)
                self.link = link
            case .changed:
                finger = location(press)
                report()
            case .ended, .cancelled, .failed:
                link?.invalidate()
                link = nil
                onChange(.ended)
            default: break
            }
        }

        private func location(_ press: UILongPressGestureRecognizer) -> CGFloat {
            guard let scroll else { return press.location(in: nil).y }
            return press.location(in: scroll).y - scroll.contentOffset.y
        }

        private func report() {
            onChange(.moved(finger + (scroll?.contentOffset.y ?? 0) - start))
        }

        /// Nahe am Rand weiterscrollen, je näher desto schneller
        @objc private func tick(_ link: CADisplayLink) {
            guard let scroll else { return }
            let edge: CGFloat = 60
            let height = scroll.bounds.height
            let push = finger < edge ? finger - edge : finger > height - edge ? finger - height + edge : 0
            guard push != 0 else { return }
            let speed = push.clamped(-edge, edge) * 10
            let limit = max(0, scroll.contentSize.height - height)
            let old = scroll.contentOffset.y
            let new = (old + speed * (link.targetTimestamp - link.timestamp)).clamped(0, limit)
            guard new != old else { return }
            scroll.contentOffset.y = new
            report()
        }
    }
}

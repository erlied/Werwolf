// Was der Erzähler beim aktuellen Schritt sieht: Vorlesetext, Hinweis und Eingabe.

public struct PromptOption: Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let emoji: String
    public let icon: String
    /// true = zurückhaltend dargestellt (die „Nein“-Auswahl)
    public let primary: Bool

    init(_ id: String, _ label: String, emoji: String, icon: String, primary: Bool = false) {
        self.id = id
        self.label = label
        self.emoji = emoji
        self.icon = icon
        self.primary = primary
    }
}

public struct PlayerPick: Sendable, Equatable {
    public let min: Int
    public let max: Int
    public let candidates: [String]
    public let noneLabel: String?

    init(_ candidates: [String], count: Int = 1, noneLabel: String? = nil) {
        min = count
        max = count
        self.candidates = candidates
        self.noneLabel = noneLabel
    }
}

public enum PromptInput: Sendable, Equatable {
    case next
    case players(PlayerPick)
    case options([PromptOption])
}

public struct BigResult: Sendable, Equatable {
    public let emoji: String
    public let label: String
    public let icon: String
}

public struct Prompt: Sendable, Equatable {
    public let kind: StepKind
    public let phaseLabel: String
    public let title: String
    public let emoji: String
    /// Schlüssel für ein Bild-Icon (Rollen-ID oder z. B. „nacht“, „tag“, „hand“); sonst wird das Emoji gezeigt
    public let icon: String?
    /// laut vorlesen
    public let read: String
    /// nur für den Erzähler
    public let hint: String?
    /// große Anzeige (z. B. Ergebnis der Seherin)
    public let big: BigResult?
    public let input: PromptInput
    public let progress: Double

    /// Vorlesetext aufgeteilt: „… schließe deine Augen“ (klein) und der eigentliche Text
    public var readParts: (sleep: String?, text: String?) {
        guard !read.isEmpty else { return (nil, nil) }
        if let cut = read.range(of: "\n\n"), read[..<cut.lowerBound].contains("schließ") {
            return (String(read[..<cut.lowerBound]), String(read[cut.upperBound...]))
        }
        return (nil, read)
    }
}

public extension GameState {
    var prompt: Prompt {
        let (title, emoji) = stepTitle
        let body = promptBody
        var read = body.read
        if !sleepText.isEmpty && current.kind != .urwolf {
            read = read.isEmpty ? sleepText : "\(sleepText)\n\n\(read)"
        }
        let total = phaseDone + queue.count + 1
        let phaseLabel =
            switch phase {
            case .night: "Nacht \(night)"
            case .day: "Tag \(day)"
            case .over: "Spielende"
            }
        return Prompt(
            kind: current.kind, phaseLabel: phaseLabel, title: title, emoji: emoji, icon: stepIcon,
            read: read, hint: body.hint, big: body.big, input: body.input,
            progress: phase == .over ? 1 : min(1, Double(phaseDone) / Double(total))
        )
    }

    /// Satz zur Bestätigung der getroffenen Auswahl
    func confirmText(_ ids: [String]) -> String {
        let who = joinNames(ids.map(nameOf))
        return switch current.kind {
        case .cupid: "\(who) wurden als Liebespaar bestimmt."
        case .wildchild: "\(who) ist das Vorbild des wilden Kindes."
        case .seer: "Die Seherin sieht sich die Karte von \(who) an."
        case .fox: "Der Fuchs schnüffelt bei \(who)."
        case .guardian: "\(who) wird diese Nacht beschützt."
        case .wolves: "Die Werwölfe haben \(who) als Opfer gewählt."
        case .whitewolf: ids.isEmpty ? "Der Weiße Werwolf tötet niemanden." : "Der Weiße Werwolf tötet \(who)."
        case .witchPoison: ids.isEmpty ? "Die Hexe benutzt keinen Gifttrank." : "\(who) wird vergiftet."
        case .captainElection: "\(who) ist jetzt Hauptmann."
        case .vote: ids.isEmpty ? "Heute wird niemand verurteilt." : "\(who) wurde vom Dorf verurteilt."
        case .hunter: "Der Jäger erschießt \(who)."
        case .successor: "\(who) ist neuer Hauptmann."
        case .nightStart, .thief, .lovers, .seerResult, .foxResult, .urwolf, .witchHeal, .generic, .dawn, .bear,
            .announce, .gameOver:
            ""
        }
    }
}

// MARK: - Titel und Icon

private extension GameState {
    /// Rolle, deren Name und Bild der Schritt zeigt
    var stepRole: RoleId? {
        switch current.kind {
        case .thief: .dieb
        case .cupid: .amor
        case .wildchild: .wildeskind
        case .seer, .seerResult: .seherin
        case .fox, .foxResult: .fuchs
        case .guardian: .heiler
        case .urwolf: .urwolf
        case .whitewolf: .weisserwolf
        case .witchHeal, .witchPoison: .hexe
        case .generic: current.role
        case .bear: .baerenfuehrer
        case .hunter: .jaeger
        case .nightStart, .lovers, .wolves, .dawn, .captainElection, .vote, .announce, .successor, .gameOver: nil
        }
    }

    var stepTitle: (String, String) {
        if let role = stepRole { return (role.def.name, role.def.emoji) }
        return switch current.kind {
        case .nightStart: ("Nacht \(night)", "🌙")
        case .lovers: ("Die Verliebten", "💞")
        case .wolves: ("Werwölfe", "🐺")
        case .dawn: ("Tag \(day)", "☀️")
        case .captainElection: ("Hauptmann-Wahl", "🎖️")
        case .vote: ("Abstimmung", "✋")
        case .announce: ("Verkündung", "📣")
        case .successor: ("Neuer Hauptmann", "🎖️")
        case .gameOver: ("Spielende", "🏁")
        default: ("", "")
        }
    }

    var stepIcon: String? {
        if let role = stepRole { return role.rawValue }
        return switch current.kind {
        case .nightStart: "nacht"
        case .dawn: "tag"
        case .lovers: "liebespaar"
        case .wolves: "werwolf"
        case .captainElection, .successor: "hauptmann"
        case .vote: "hand"
        case .announce: (current.deaths ?? []).isEmpty ? "verkuendung" : "grab"
        case .gameOver: winner == .werwolf ? "wolfmond" : winner == .niemand ? "grab" : "pokal"
        default: nil
        }
    }
}

// MARK: - Inhalt je Schritt

private struct PromptBody {
    var read = ""
    var hint: String?
    var big: BigResult?
    var input = PromptInput.next
}

private extension GameState {
    var promptBody: PromptBody {
        let alive = alivePlayers
        let aliveIds = alive.map(\.id)
        func wake(_ role: RoleId) -> String { role.def.night?.wake ?? "" }
        func others(than group: [Player]) -> [String] { aliveIds.filter { id in !group.contains { $0.id == id } } }
        var b = PromptBody()

        switch current.kind {
        case .nightStart:
            b.read = "Es wird Nacht im Dorf. Alle schließen die Augen."
            b.hint = night == 1 ? "Warte, bis wirklich alle die Augen geschlossen haben." : nil

        case .thief:
            b.read = wake(.dieb)
            let bothWolves = extraCards.allSatisfy { $0.def.team == .werwolf }
            b.hint =
                "Dieb: \(aliveWithRole(.dieb)?.name ?? "?"). Zeige ihm die beiden Karten."
                + (bothWolves ? " Beide sind Werwölfe – er muss einen nehmen." : "")
            var options = extraCards.enumerated().map { i, r in
                PromptOption("card\(i)", "Nimmt \(r.def.name)", emoji: r.def.emoji, icon: r.rawValue)
            }
            if !bothWolves {
                options.append(
                    PromptOption("keep", "Tauscht nicht (wird Dorfbewohner)", emoji: "🙅", icon: "karten-schloss"))
            }
            b.input = .options(options)

        case .cupid:
            b.read = wake(.amor)
            b.hint = "Amor: \(aliveWithRole(.amor)?.name ?? "?"). Tippe die beiden Verliebten an."
            b.input = .players(PlayerPick(aliveIds, count: 2))

        case .lovers:
            b.read =
                settings.loversShowCards
                ? "Ich berühre jetzt die beiden Verliebten an der Schulter. Verliebte, öffnet eure Augen, erkennt euch und zeigt euch gegenseitig eure Karten. … Verliebte, schließt eure Augen."
                : "Ich berühre jetzt die beiden Verliebten an der Schulter. Verliebte, öffnet eure Augen und erkennt euch – eure Karten behaltet ihr für euch. … Verliebte, schließt eure Augen."
            b.hint = "Berühre \(joinNames((lovers ?? []).map(nameOf)))."

        case .wildchild:
            let kids = alive.filter { $0.role == .wildeskind }
            b.read = wake(.wildeskind)
            b.hint = "Wildes Kind: \(groupNames(kids))"
            b.input = .players(PlayerPick(others(than: kids)))

        case .seer:
            let seers = powered(.seherin)
            b.read = wake(.seherin)
            b.hint = "Seherin: \(groupNames(seers))"
            b.input = .players(PlayerPick(others(than: seers)))

        case .seerResult:
            guard let t = player(current.pid) else { break }
            b.big = BigResult(emoji: t.role.def.emoji, label: "\(t.name): \(t.role.def.name)", icon: t.role.rawValue)
            b.hint =
                "Zeige der Seherin die Rolle von \(t.name)."
                + (t.infected ? " Achtung: infiziert – zählt als Werwolf." : "")
                + (t.role == .wildeskind && wildChildTurned ? " Das wilde Kind ist inzwischen ein Werwolf." : "")

        case .fox:
            let need = min(3, aliveIds.count)
            b.read = wake(.fuchs)
            b.hint = "Fuchs: \(groupNames(powered(.fuchs))). Er zeigt auf \(need) Spieler."
            b.input = .players(PlayerPick(aliveIds, count: need))

        case .foxResult:
            if current.result == true {
                b.big = BigResult(emoji: "👍", label: "Ja – ein Werwolf ist dabei", icon: "fuchs-ja")
                b.hint = "Nicke dem Fuchs zu."
            } else {
                b.big = BigResult(emoji: "👎", label: "Kein Werwolf dabei", icon: "fuchs-nein")
                b.hint = "Schüttle den Kopf. Der Fuchs verliert seine Gabe für den Rest des Spiels."
            }

        case .guardian:
            b.read = wake(.heiler)
            b.hint =
                "Heiler: \(groupNames(powered(.heiler)))."
                + (guardLast.map { " Letzte Nacht geschützt: \(nameOf($0)) (nicht erneut erlaubt)." } ?? "")
            b.input = .players(PlayerPick(aliveIds.filter { $0 != guardLast }))

        case .wolves:
            b.read = wake(.werwolf)
            b.hint = wolvesHint
            b.input = .players(PlayerPick(aliveIds))

        case .urwolf:
            let victim = nameOf(nightData.wolfTarget)
            b.read = wake(.urwolf)
            b.hint =
                "Urwolf: \(groupNames(alive.filter { $0.role == .urwolf })). Opfer: \(victim). Wird infiziert, stirbt das Opfer nicht und ist ab sofort Werwolf. Berühre es später heimlich, damit es Bescheid weiß."
            b.input = .options([
                PromptOption("infect", "\(victim) infizieren", emoji: "🧪", icon: "infizieren"),
                PromptOption("no", "Nicht infizieren", emoji: "✋", icon: "hand", primary: true),
            ])

        case .whitewolf:
            let white = aliveWithRole(.weisserwolf)
            b.read = wake(.weisserwolf)
            b.hint = "Weißer Werwolf: \(white?.name ?? "?")"
            b.input = .players(
                PlayerPick(alive.filter { $0.id != white?.id && isWerewolf($0) }.map(\.id), noneLabel: "Niemand"))

        case .witchHeal:
            witchHeal(&b)

        case .witchPoison:
            if potions.poison {
                b.read = "Willst du deinen Gifttrank benutzen? Dann zeige auf einen Spieler."
                b.hint = "Hexe: \(groupNames(powered(.hexe)))"
                b.input = .players(PlayerPick(aliveIds, noneLabel: "Kein Gift"))
            } else {
                b.hint = "Gifttrank ist schon verbraucht."
            }

        case .generic:
            if let role = current.role {
                b.read = wake(role)
                b.hint = "\(role.def.name): \(groupNames(alive.filter { $0.role == role }))"
            }

        case .dawn, .announce, .bear:
            b.read = current.text ?? ""
            b.hint = current.hint.flatMap { $0.isEmpty ? nil : $0 }

        case .captainElection:
            b.read =
                "Das Dorf wählt nun einen Hauptmann. Seine Stimme zählt bei Abstimmungen doppelt. Stimmt per Handzeichen ab."
            b.input = .players(PlayerPick(aliveIds))

        case .vote:
            b.read = "Das Dorf berät sich. Wer ist verdächtig? Stimmt per Handzeichen ab, wer heute hingerichtet wird."
            let noVote = alive.filter { !$0.canVote }.map(\.name)
            let hint = joinLines([
                player(captain)?.alive == true ? "Hauptmann \(nameOf(captain)): Stimme zählt doppelt." : "",
                noVote.isEmpty ? "" : "Nicht stimmberechtigt: \(noVote.joined(separator: ", "))",
            ])
            b.hint = hint.isEmpty ? nil : hint
            b.input = .players(PlayerPick(aliveIds, noneLabel: "Niemand"))

        case .hunter:
            let name = nameOf(current.pid)
            b.read =
                "\(name) war der Jäger und nimmt jemanden mit in den Tod. \(name), zeige auf den Spieler, den du mitnimmst."
            b.input = .players(PlayerPick(aliveIds))

        case .successor:
            let name = nameOf(current.pid)
            if player(current.pid)?.removed == true {
                b.read = "\(name) hat das Spiel verlassen. Das Dorf braucht einen neuen Hauptmann."
                b.hint = "Wähle den neuen Hauptmann aus."
            } else {
                b.read = "\(name) war Hauptmann und bestimmt jetzt einen Nachfolger."
            }
            b.input = .players(PlayerPick(aliveIds.filter { $0 != current.pid }))

        case .gameOver:
            b.read = winner?.label ?? ""
        }
        return b
    }

    var wolvesHint: String {
        let wolves = alivePlayers.filter(isWerewolf).map { p in
            if p.infected { return "\(p.name) (infiziert)" }
            if p.role == .wildeskind { return "\(p.name) (wildes Kind)" }
            return p.role == .werwolf ? p.name : "\(p.name) (\(p.role.def.name))"
        }
        let girls = powered(.maedchen).map(\.name)
        let girlHint =
            switch girls.count {
            case 0: ""
            case 1: "Das kleine Mädchen (\(girls[0])) darf blinzeln."
            default: "Die kleinen Mädchen (\(joinNames(girls))) dürfen blinzeln."
            }
        return joinLines(["Werwölfe: \(wolves.joined(separator: ", "))", girlHint])
    }

    func witchHeal(_ b: inout PromptBody) {
        let witches = powered(.hexe)
        let victim = wolfVictim
        let selfVictim = witches.contains { $0.id == victim }
        var lines = [RoleId.hexe.def.night?.wake ?? ""]
        lines.append(victim == nil ? "In dieser Nacht gibt es kein Opfer." : "Ich zeige dir das Opfer dieser Nacht.")
        if potions.heal && victim != nil { lines.append("Willst du deinen Heiltrank benutzen?") }
        b.read = lines.joined(separator: " ")
        b.hint = joinLines([
            "Hexe: \(groupNames(witches))" + (victim.map { ". Zeige auf \(nameOf($0))." } ?? ""),
            potions.heal ? "" : "Heiltrank ist schon verbraucht.",
            potions.heal && selfVictim && !settings.witchSelfHeal
                ? "Die Hexe darf sich laut Hausregel nicht selbst retten." : "",
        ])
        if let victim { b.big = BigResult(emoji: "🎯", label: "Opfer: \(nameOf(victim))", icon: "ziel") }
        if potions.heal && victim != nil && (settings.witchSelfHeal || !selfVictim) {
            b.input = .options([
                PromptOption("heal", "Heiltrank benutzen", emoji: "🧪", icon: "heiltrank"),
                PromptOption("no", "Nicht heilen", emoji: "✋", icon: "hand", primary: true),
            ])
        }
    }
}

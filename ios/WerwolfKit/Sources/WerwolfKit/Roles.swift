// Rollen als reine Daten. Neue Rolle: Eintrag hier ergänzen
// (und, falls sie eine besondere Wirkung hat, einen Handler in Engine.swift).

public enum Team: String, Codable, Sendable, CaseIterable {
    case dorf, werwolf, solo

    public var label: String {
        switch self {
        case .dorf: "Dorf"
        case .werwolf: "Werwölfe"
        case .solo: "Allein"
        }
    }
}

/// Reihenfolge der Fälle = Reihenfolge der Rollen in allen Listen.
public enum RoleId: String, Codable, Sendable, CaseIterable, Hashable, CodingKeyRepresentable {
    case dorfbewohner, werwolf, seherin, hexe, jaeger, amor, maedchen, dieb, fuchs, weisserwolf, urwolf
    case dorfdepp, alte, heiler, ritter, baerenfuehrer, wildeskind

    public var def: RoleDef { RoleDef.byId[self]! }
}

public enum NightWhen: String, Codable, Sendable {
    /// nur Nacht 1, jede Nacht, jede zweite Nacht (2, 4, 6 …)
    case first, every, even
}

public struct NightDef: Sendable, Equatable {
    /// Position in der Nacht, kleiner = früher
    public let order: Int
    public let when: NightWhen
    /// Vorlesetext: Aufwecken + Aufgabe
    public let wake: String
    /// Vorlesetext: Einschlafen
    public let sleep: String
}

public struct RoleDef: Sendable, Equatable, Identifiable {
    public let id: RoleId
    public let name: String
    public let emoji: String
    public let team: Team
    /// eine Zeile für die Karte beim Verteilen
    public let short: String
    /// ausführliche Regel für die ⓘ-Info
    public let description: String
    /// false = Grundspiel, true = Extra-Rolle
    public let expansion: Bool
    /// nur einmal pro Spiel erlaubt (alle anderen Rollen dürfen mehrfach vorkommen und handeln dann gemeinsam)
    public let single: Bool
    public let night: NightDef?

    init(
        id: RoleId, name: String, emoji: String, team: Team, expansion: Bool, single: Bool,
        short: String, description: String, night: NightDef? = nil
    ) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.team = team
        self.expansion = expansion
        self.single = single
        self.short = short
        self.description = description
        self.night = night
    }

    static let byId = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// Alle Rollen in fester Reihenfolge
    public static let all: [RoleDef] = [
        RoleDef(
            id: .dorfbewohner, name: "Dorfbewohner", emoji: "🧑‍🌾", team: .dorf, expansion: false, single: false,
            short: "Du hast keine Fähigkeit. Diskutiere tagsüber mit, finde die Werwölfe und stimme gegen sie ab.",
            description: "Hat keine besondere Fähigkeit. Diskutiert tagsüber mit, verdächtigt und stimmt ab. Das Dorf gewinnt, wenn alle Werwölfe tot sind."
        ),
        RoleDef(
            id: .werwolf, name: "Werwolf", emoji: "🐺", team: .werwolf, expansion: false, single: false,
            short: "Wach nachts mit den anderen Werwölfen auf und zeigt gemeinsam auf ein Opfer, das ihr töten wollt. Tagsüber spielst du einen harmlosen Dorfbewohner.",
            description: "Erwacht jede Nacht mit den anderen Werwölfen. Gemeinsam zeigen sie auf ein Opfer. Tagsüber tun sie so, als wären sie harmlose Dorfbewohner. Die Werwölfe gewinnen, wenn nur noch Werwölfe leben.",
            night: NightDef(
                order: 70, when: .every,
                wake: "Werwölfe, öffnet eure Augen. Einigt euch leise und zeigt auf euer Opfer.",
                sleep: "Werwölfe, schließt eure Augen."
            )
        ),
        RoleDef(
            id: .seherin, name: "Seherin", emoji: "🔮", team: .dorf, expansion: false, single: false,
            short: "Zeig jede Nacht auf einen Spieler, der Erzähler zeigt dir seine Rolle. Hilf dem Dorf, ohne dich zu verraten.",
            description: "Erwacht jede Nacht und zeigt auf einen Spieler. Der Erzähler zeigt ihr dessen Rolle. Sie muss ihr Wissen geschickt einsetzen, ohne sich zu verraten.",
            night: NightDef(
                order: 40, when: .every,
                wake: "Seherin, öffne deine Augen. Zeige auf den Spieler, dessen Karte du sehen willst.",
                sleep: "Seherin, schließe deine Augen."
            )
        ),
        RoleDef(
            id: .hexe, name: "Hexe", emoji: "🧙‍♀️", team: .dorf, expansion: false, single: false,
            short: "Nachts zeigt dir der Erzähler das Opfer. Einmal im Spiel darfst du das Opfer heilen und einmal jemanden töten.",
            description: "Erwacht nach den Werwölfen. Der Erzähler zeigt ihr das Opfer. Mit dem Heiltrank kann sie es retten, mit dem Gifttrank einen Spieler töten. Jeder Trank wirkt nur einmal im Spiel. Sie darf beide Tränke in derselben Nacht benutzen.",
            night: NightDef(
                order: 90, when: .every,
                wake: "Hexe, öffne deine Augen.",
                sleep: "Hexe, schließe deine Augen."
            )
        ),
        RoleDef(
            id: .jaeger, name: "Jäger", emoji: "🏹", team: .dorf, expansion: false, single: false,
            short: "Töten dich die Werwölfe oder das Dorf, zeigst du sofort auf einen Spieler. Er wird mit dir sterben.",
            description: "Wird der Jäger von den Werwölfen getötet oder vom Dorf hingerichtet, zeigt er sofort auf einen Spieler. Dieser stirbt ebenfalls. Per Hausregel schießt er bei jedem Tod."
        ),
        RoleDef(
            id: .amor, name: "Amor", emoji: "💘", team: .dorf, expansion: false, single: true,
            short: "Zeig in der ersten Nacht auf zwei Spieler, du kannst auch auf dich selbst zeigen. Sie sind verliebt: Stirbt einer, stirbt der andere mit.",
            description: "Erwacht nur in der ersten Nacht und bestimmt zwei Spieler (auch sich selbst) als Liebespaar. Stirbt einer der Verliebten, stirbt der andere sofort aus Kummer. Gehören beide verschiedenen Lagern an, gewinnen sie nur, wenn sie als Letzte übrig sind.",
            night: NightDef(
                order: 20, when: .first,
                wake: "Amor, öffne deine Augen. Zeige auf die zwei Spieler, die sich verlieben sollen.",
                sleep: "Amor, schließe deine Augen."
            )
        ),
        RoleDef(
            id: .maedchen, name: "Kleines Mädchen", emoji: "👧", team: .dorf, expansion: true, single: false,
            short: "Sind die Werwölfe wach, darfst du heimlich blinzeln. Lass dich nicht dabei erwischen. (Du darfst nur schauen, wenn die Werwölfe wach sind!)",
            description: "Darf während der Werwolf-Phase heimlich die Augen einen Spalt öffnen. Wird sie dabei von einem Werwolf erwischt, kann sie zum nächsten Opfer werden."
        ),
        RoleDef(
            id: .dieb, name: "Dieb", emoji: "🦹", team: .dorf, expansion: true, single: true,
            short: "In der ersten Nacht zeigt dir der Erzähler zwei Karten. Du darfst eine nehmen und spielst dann diese Rolle.",
            description: "Im Spiel sind zwei Karten mehr als Spieler. Der Dieb sieht in der ersten Nacht die beiden übrigen Karten und darf eine davon nehmen. Er spielt dann diese Rolle. Sind beide Karten Werwölfe, muss er einen nehmen. Tauscht er nicht, ist er ein einfacher Dorfbewohner.",
            night: NightDef(
                order: 10, when: .first,
                wake: "Dieb, öffne deine Augen. Hier sind zwei Karten. Du darfst eine davon nehmen.",
                sleep: "Dieb, schließe deine Augen."
            )
        ),
        RoleDef(
            id: .fuchs, name: "Fuchs", emoji: "🦊", team: .dorf, expansion: true, single: false,
            short: "Zeig jede Nacht auf drei Spieler. Der Erzähler sagt dir, ob unter ihnen ein Werwolf ist. Ist keiner dabei, verlierst du deine Gabe.",
            description: "Erwacht jede Nacht und zeigt auf drei Spieler. Ist mindestens einer davon ein Werwolf, nickt der Erzähler. Ist keiner der drei ein Werwolf, verliert der Fuchs seine Gabe für den Rest des Spiels.",
            night: NightDef(
                order: 50, when: .every,
                wake: "Fuchs, öffne deine Augen. Zeige auf drei Spieler, bei denen du schnüffeln willst.",
                sleep: "Fuchs, schließe deine Augen."
            )
        ),
        RoleDef(
            id: .weisserwolf, name: "Weißer Werwolf", emoji: "🤍", team: .solo, expansion: true, single: true,
            short: "Du wachst mit den Werwölfen auf. Jede zweite Nacht darfst du allein einen Werwolf töten. Du gewinnst nur, wenn du als Letzter übrig bist.",
            description: "Erwacht jede Nacht mit den Werwölfen. In jeder zweiten Nacht erwacht er danach allein und darf einen Werwolf töten. Er gewinnt nur, wenn er als Letzter überlebt.",
            night: NightDef(
                order: 80, when: .even,
                wake: "Weißer Werwolf, öffne deine Augen. Du darfst einen Werwolf töten – zeige auf ihn oder schüttle den Kopf.",
                sleep: "Weißer Werwolf, schließe deine Augen."
            )
        ),
        RoleDef(
            id: .urwolf, name: "Urwolf", emoji: "👹", team: .werwolf, expansion: true, single: false,
            short: "Du bist ein Werwolf. Einmal im Spiel kannst du das ausgewählte Opfer infizieren: Es stirbt nicht, sondern wird Werwolf.",
            description: "Ist ein Werwolf. Einmal pro Spiel kann er, nachdem die Werwölfe ihr Opfer gewählt haben, entscheiden, es zu infizieren statt zu fressen. Das Opfer stirbt nicht, wird heimlich zum Werwolf und behält seine bisherige Fähigkeit.",
            night: NightDef(
                order: 75, when: .every,
                wake: "Urwolf, willst du das Opfer infizieren? Hebe die Hand, wenn ja.",
                sleep: ""
            )
        ),
        RoleDef(
            id: .dorfdepp, name: "Dorfdepp", emoji: "🤪", team: .dorf, expansion: true, single: false,
            short: "Verurteilt dich das Dorf, zeig deine Karte. Du überlebst, darfst aber nicht mehr abstimmen.",
            description: "Wird der Dorfdepp vom Dorf zum Tode verurteilt, deckt er seine Karte auf und das Dorf verschont ihn. Er bleibt im Spiel, darf aber nicht mehr abstimmen. Wird er ein zweites Mal verurteilt, stirbt er."
        ),
        RoleDef(
            id: .alte, name: "Die Alte", emoji: "👵", team: .dorf, expansion: true, single: false,
            short: "Du überlebst den ersten Angriff der Werwölfe. Wählen die Dorfbewohner dich raus, verlieren alle Dorfbewohner ihre Fähigkeiten.",
            description: "Übersteht den ersten Angriff der Werwölfe. Wird sie vom Dorf, vom Jäger oder von der Hexe getötet, verlieren alle Dorfbewohner ihre besonderen Fähigkeiten."
        ),
        RoleDef(
            id: .heiler, name: "Heiler", emoji: "🛡️", team: .dorf, expansion: true, single: false,
            short: "Zeig jede Nacht auf einen Spieler, den du vor den Werwölfen schützen willst – du kannst auch auf dich selbst zeigen. Nie zweimal hintereinander denselben.",
            description: "Erwacht jede Nacht vor den Werwölfen und beschützt einen Spieler (auch sich selbst). Diesen können die Werwölfe in dieser Nacht nicht töten. Er darf nicht zwei Nächte hintereinander denselben Spieler schützen. Gegen den Gifttrank hilft der Schutz nicht.",
            night: NightDef(
                order: 60, when: .every,
                wake: "Heiler, öffne deine Augen. Zeige auf den Spieler, den du diese Nacht beschützen willst.",
                sleep: "Heiler, schließe deine Augen."
            )
        ),
        RoleDef(
            id: .ritter, name: "Ritter mit dem rostigen Schwert", emoji: "⚔️", team: .dorf, expansion: true, single: false,
            short: "Fressen dich die Werwölfe, stirbt in der nächsten Nacht der erste Werwolf zu deiner Linken.",
            description: "Wird der Ritter von den Werwölfen getötet, steckt sich der erste Werwolf zu seiner Linken am rostigen Schwert an und stirbt in der folgenden Nacht. Die Spielerliste gilt als Sitzreihenfolge im Uhrzeigersinn: links ist der nächste Spieler in der Liste."
        ),
        RoleDef(
            id: .baerenfuehrer, name: "Bärenführer", emoji: "🐻", team: .dorf, expansion: true, single: false,
            short: "Du musst nichts tun. Sitzt ein Werwolf direkt neben dir, macht der Erzähler ein Brummgeräusch, damit du es weißt.",
            description: "Jeden Morgen brummt der Bär, wenn mindestens einer der beiden lebenden Sitznachbarn des Bärenführers ein Werwolf ist. Der Erzähler brummt dann laut."
        ),
        RoleDef(
            id: .wildeskind, name: "Wildes Kind", emoji: "🧒", team: .dorf, expansion: true, single: false,
            short: "Zeig in der ersten Nacht auf dein Vorbild. Solange es lebt, gehörst du zum Dorf. Stirbt es, wirst du Werwolf.",
            description: "Wählt in der ersten Nacht ein Vorbild. Solange das Vorbild lebt, ist das wilde Kind ein Dorfbewohner. Stirbt das Vorbild, wird das wilde Kind zum Werwolf und erwacht ab dann mit den Werwölfen.",
            night: NightDef(
                order: 30, when: .first,
                wake: "Wildes Kind, öffne deine Augen. Zeige auf dein Vorbild.",
                sleep: "Wildes Kind, schließe deine Augen."
            )
        ),
    ]
}

/// Infos zum Hauptmann-Titel (keine Karte)
public enum HauptmannInfo {
    public static let name = "Hauptmann"
    public static let emoji = "🎖️"
    public static let description =
        "Wird am ersten Tag vom Dorf gewählt. Seine Stimme zählt doppelt. Stirbt er, bestimmt er sofort einen Nachfolger."
}

// MARK: - Rollenzahlen

/// Anzahl je Rolle. Zum Durchlaufen immer `RoleDef.all` benutzen – Dictionarys haben keine feste Reihenfolge.
public typealias RoleCounts = [RoleId: Int]

/// Anzahl Werwölfe je Spielerzahl nach der Tabelle der Anleitung (S. 10):
/// 8–11 Spieler: 2, 12–18: 3. Darunter 1, darüber etwa jeder fünfte Spieler (mindestens 4).
public func wolfCount(_ players: Int) -> Int {
    if players <= 7 { return 1 }
    if players <= 11 { return 2 }
    if players <= 18 { return 3 }
    return max(4, Int((Double(players) / 5).rounded()))
}

/// Vorschlag für die Rollenverteilung je Spielerzahl
public func suggestRoles(_ playerCount: Int) -> RoleCounts {
    let wolves = wolfCount(playerCount)
    var roles: RoleCounts = [.werwolf: wolves, .seherin: 1]
    var used = wolves + 1
    for id in [RoleId.hexe, .jaeger, .amor, .maedchen] where used < playerCount - 1 {
        roles[id] = 1
        used += 1
    }
    if playerCount > used { roles[.dorfbewohner] = playerCount - used }
    return roles
}

/// Passt die Rollen an eine neue Spielerzahl an: Sonderrollen bleiben, Werwölfe werden auf die
/// passende Zahl gesetzt, der Rest wird mit Dorfbewohnern aufgefüllt bzw. gekürzt. Reicht das nicht,
/// fallen Sonderrollen weg (Extra-Rollen zuerst, von hinten nach vorne).
public func fitRoles(_ base: RoleCounts, _ playerCount: Int) -> RoleCounts {
    var roles = base
    func count(_ id: RoleId) -> Int { roles[id] ?? 0 }
    func total() -> Int { roles.values.reduce(0, +) }
    let need = playerCount + (count(.dieb) > 0 ? 2 : 0)
    let otherWolves = count(.urwolf) + count(.weisserwolf)
    roles[.werwolf] = max(0, wolfCount(playerCount) - otherWolves)
    if count(.werwolf) + otherWolves == 0 { roles[.werwolf] = 1 }
    roles[.dorfbewohner] = 0
    // zu viele Karten: Sonderrollen entfernen (Extras zuerst, dann Grundspiel), Werwölfe zuletzt
    let special = RoleDef.all.filter { ![.dorfbewohner, .werwolf, .urwolf, .weisserwolf].contains($0.id) }
    let removable = (special.filter { !$0.expansion } + special.filter(\.expansion)).reversed().map(\.id)
    while total() > need {
        if let id = removable.first(where: { count($0) > 0 }) {
            roles[id] = count(id) - 1
        } else if count(.werwolf) > 1 {
            roles[.werwolf] = count(.werwolf) - 1
        } else {
            break
        }
    }
    roles[.dorfbewohner] = max(0, need - total())
    return roles.filter { $0.value > 0 }
}

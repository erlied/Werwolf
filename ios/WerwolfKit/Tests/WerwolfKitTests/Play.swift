import Foundation
import Testing

@testable import WerwolfKit

let names = ["Anna", "Ben", "Cleo", "Dana", "Emil", "Finn", "Greta", "Hugo", "Ida", "Jan"]

/// Testpartie: Spieler in fester Reihenfolge, Karte i geht an Spieler i. IDs = Namen in Kleinbuchstaben.
@dynamicMemberLookup
struct Play {
    var state: GameState

    subscript<T>(dynamicMember path: KeyPath<GameState, T>) -> T { state[keyPath: path] }

    init(_ deck: [RoleId], _ settings: Settings = Settings(), players: Int? = nil) throws {
        state = try GameState.newGame(
            players: names.prefix(players ?? deck.count).map { (id: $0.lowercased(), name: $0) }, deck: deck,
            settings: settings)
    }

    var kind: StepKind { state.current.kind }
    var queued: [StepKind] { state.queue.map(\.kind) }
    var candidates: [String]? {
        if case .players(let pick) = state.prompt.input { pick.candidates } else { nil }
    }
    var options: [String]? {
        if case .options(let options) = state.prompt.input { options.map(\.id) } else { nil }
    }

    func player(_ name: String) throws -> Player { try #require(state.player(name.lowercased())) }
    func alive(_ name: String) throws -> Bool { try player(name).alive }

    mutating func next(_ kind: StepKind, at location: SourceLocation = #_sourceLocation) throws {
        try step(kind, .next, location)
    }

    mutating func pick(_ kind: StepKind, _ names: String..., at location: SourceLocation = #_sourceLocation) throws {
        try step(kind, .players(names.map { $0.lowercased() }), location)
    }

    mutating func option(_ kind: StepKind, _ id: String, at location: SourceLocation = #_sourceLocation) throws {
        try step(kind, .option(id), location)
    }

    private mutating func step(_ kind: StepKind, _ input: Input, _ location: SourceLocation) throws {
        try #require(state.current.kind == kind, sourceLocation: location)
        state = try #require(state.submit(input), sourceLocation: location)
    }

    mutating func remove(_ name: String) throws { state = try #require(state.removingPlayer(name.lowercased())) }
    mutating func kill(_ name: String) throws { state = try #require(state.killingPlayer(name.lowercased())) }
    mutating func revive(_ name: String) throws { state = try #require(state.revivingPlayer(name.lowercased())) }
    mutating func switchPhase(toNight: Bool) throws { state = try #require(state.switchingPhase(toNight: toNight)) }
}

func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: nil, subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

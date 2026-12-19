import Foundation

/// A stored game. The enum keeps each ruleset a value type and still lets the app
/// hold one variable for whichever game the player picked.
public enum PlayableGame: SolitaireGame {
    case tableau(TableauGame)

    public static func make(id: String, dealNumber: Int = 1) -> PlayableGame? {
        if let variant = TableauVariant.allCases.first(where: { $0.metadata.id == id }) {
            return .tableau(TableauGame(variant: variant, dealNumber: dealNumber))
        }
        return nil
    }

    public var metadata: GameMetadata { read(\.metadata) }

    public var state: GameState {
        get { read(\.state) }
        set { update { $0.state = newValue } }
    }

    public var history: UndoRedoStack<Move> {
        get { read(\.history) }
        set { update { $0.history = newValue } }
    }

    public var nextMoveID: Int {
        get { read(\.nextMoveID) }
        set { update { $0.nextMoveID = newValue } }
    }

    public var layout: LayoutMap { read(\.layout) }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        update { $0.dealFresh(seed: seed, number: number) }
    }

    public func canDealStock() -> Bool { read { $0.canDealStock() } }

    public mutating func performStockDeal() {
        update { $0.performStockDeal() }
    }

    public func proposedMoves() -> [Move] { read { $0.proposedMoves() } }

    public mutating func performProposed(_ move: Move) {
        update { $0.performProposed(move) }
    }

    public func isWonState() -> Bool { read { $0.isWonState() } }

    public mutating func autoComplete() -> [Move] {
        update { $0.autoComplete() }
    }

    private func read<T>(_ body: (any SolitaireGame) -> T) -> T {
        switch self {
        case .tableau(let game): return body(game)
        }
    }

    private mutating func update<T>(_ body: (inout TableauGame) -> T) -> T {
        switch self {
        case .tableau(var game):
            let value = body(&game)
            self = .tableau(game)
            return value
        }
    }
}

public enum GameCatalog {
    public static var allMetadata: [GameMetadata] {
        TableauVariant.allCases.map(\.metadata)
    }

    public static func metadata(id: String) -> GameMetadata? {
        allMetadata.first { $0.id == id }
    }

    public static func make(id: String, dealNumber: Int = 1) -> PlayableGame? {
        PlayableGame.make(id: id, dealNumber: dealNumber)
    }
}

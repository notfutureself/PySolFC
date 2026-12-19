import Foundation

/// One value the interface can store, whichever ruleset is in play.
/// Requirements forward to the inner game. Undo and hints come from the protocol defaults,
/// which write state and history back through these setters.
public struct PlayableGame: SolitaireGame {
    private var game: any SolitaireGame

    public init(game: any SolitaireGame) {
        self.game = game
    }

    public var metadata: GameMetadata { game.metadata }

    public var state: GameState {
        get { game.state }
        set { game.state = newValue }
    }

    public var history: UndoRedoStack<Move> {
        get { game.history }
        set { game.history = newValue }
    }

    public var nextMoveID: Int {
        get { game.nextMoveID }
        set { game.nextMoveID = newValue }
    }

    public var layout: LayoutMap { game.layout }
    public var presentsStock: Bool { game.presentsStock }
    public var presentsWaste: Bool { game.presentsWaste }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        game.dealFresh(seed: seed, number: number)
    }

    public func canDealStock() -> Bool { game.canDealStock() }

    public mutating func performStockDeal() {
        game.performStockDeal()
    }

    public func proposedMoves() -> [Move] { game.proposedMoves() }

    public mutating func performProposed(_ move: Move) {
        game.performProposed(move)
    }

    public func isWonState() -> Bool { game.isWonState() }

    public mutating func autoComplete() -> [Move] {
        game.autoComplete()
    }
}

public enum GameCatalog {
    public static var allMetadata: [GameMetadata] {
        TableauVariant.allCases.map(\.metadata) + [
            PyramidGame.metadata,
            GolfGame.metadata,
            TriPeaksGame.metadata,
            AcesUpGame.metadata,
            AccordionGame.metadata
        ]
    }

    public static func metadata(id: String) -> GameMetadata? {
        allMetadata.first { $0.id == id }
    }

    public static func make(id: String, dealNumber: Int = 1) -> PlayableGame? {
        if let variant = TableauVariant.allCases.first(where: { $0.metadata.id == id }) {
            return PlayableGame(game: TableauGame(variant: variant, dealNumber: dealNumber))
        }
        switch id {
        case PyramidGame.metadata.id:
            return PlayableGame(game: PyramidGame(dealNumber: dealNumber))
        case GolfGame.metadata.id:
            return PlayableGame(game: GolfGame(dealNumber: dealNumber))
        case TriPeaksGame.metadata.id:
            return PlayableGame(game: TriPeaksGame(dealNumber: dealNumber))
        case AcesUpGame.metadata.id:
            return PlayableGame(game: AcesUpGame(dealNumber: dealNumber))
        case AccordionGame.metadata.id:
            return PlayableGame(game: AccordionGame(dealNumber: dealNumber))
        default:
            return nil
        }
    }

    /// A different registered game, so Surprise Me does not reload the one already open.
    public static func surpriseID(excluding current: String, using generator: inout some RandomNumberGenerator) -> String {
        let ids = allMetadata.map(\.id)
        let others = ids.filter { $0 != current }
        let choices = others.isEmpty ? ids : others
        guard !choices.isEmpty else { return current }
        return choices[Int.random(in: 0..<choices.count, using: &generator)]
    }
}

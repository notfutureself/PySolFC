import Foundation

/// Golf. Seven columns of five face-up cards. Play a card one rank up or down onto the waste,
/// with no King-Ace wrap. One pass through the stock. The tableau must be cleared.
public struct GolfGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "golf",
        name: "Golf",
        category: "Golf type",
        difficulty: .easy,
        rulesSummary: "Seven columns of five cards, all face up. Only the top card of a column plays, and only onto the waste, one rank higher or lower regardless of suit. A King does not meet an Ace. Draw one card. No redeal. Clear the columns.",
        decks: 1
    )

    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int

    public static let columnCount = 7
    public static let rows = 5

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(talon: [0], waste: [1], tableau: Array(2..<(2 + Self.columnCount)))
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = Deck.standard()
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        var piles = [
            Pile(id: 0, kind: .talon, label: "Stock"),
            Pile(id: 1, kind: .waste, label: "Waste")
        ]
        for index in 0..<Self.columnCount {
            piles.append(Pile(id: 2 + index, kind: .tableau, label: "Column \(index + 1)"))
        }
        for _ in 0..<Self.rows {
            for column in 2..<piles.count {
                var card = deck.removeLast()
                card.faceUp = true
                piles[column].cards.append(card)
            }
        }
        var waste = deck.removeLast()
        waste.faceUp = true
        piles[1].cards = [waste]
        piles[0].cards = deck.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        StockCycling.canDraw(
            talonCount: state.piles[0].cards.count,
            wasteCount: state.piles[1].cards.count,
            round: state.round,
            maxRounds: state.maxRounds
        )
    }

    public mutating func performStockDeal() {
        StockCycling.draw(state: &state, talon: 0, waste: 1, count: 1, keepTalonTopFaceUp: false)
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        var moves: [Move] = []
        guard let waste = state.piles[1].top else { return moves }
        for column in layout.tableau {
            guard let card = state.piles[column].top else { continue }
            guard RulePrimitives.ranksAdjacent(card.rank, waste.rank, wrap: false) else { continue }
            moves.append(Move(
                action: .transfer(from: column, to: 1, count: 1),
                label: "Play \(card.displayName) onto \(waste.displayName)",
                hintScore: 520 + state.piles[column].cards.count
            ))
        }
        if canDealStock() {
            moves.append(Move(action: .stockDeal, label: "Deal from the stock", hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .transfer(let from, let to, let count):
            let moved = Array(state.piles[from].cards.suffix(count))
            state.piles[from].cards.removeLast(count)
            state.piles[to].cards.append(contentsOf: moved)
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        layout.tableau.allSatisfy { state.piles[$0].cards.isEmpty }
    }

    private mutating func recomputeScore() {
        let left = layout.tableau.reduce(0) { $0 + state.piles[$1].cards.count }
        state.score = Self.columnCount * Self.rows - left
    }
}

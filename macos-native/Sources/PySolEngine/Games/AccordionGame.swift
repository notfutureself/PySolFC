import Foundation

/// Accordion. Cards sit in one row. A card may move one or three places to the left
/// onto a card of the same suit or rank. The covered card is removed and the row closes up.
public struct AccordionGame: SolitaireGame {
    public static let metadata = GameMetadata(
        id: "accordion",
        name: "Accordion",
        category: "Accordion type",
        difficulty: .medium,
        rulesSummary: "Deal three cards, then one at a time to the end of the row. Move a card one or three places to the left onto a card of the same suit or the same rank. The covered card is removed and the gap closes. Finish with a single card.",
        decks: 1
    )

    public var metadata: GameMetadata { Self.metadata }
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int

    public static let rowIndex = 0
    public static let foundationIndex = 1
    public static let talonIndex = 2

    public init(dealNumber: Int = 1) {
        state = .empty
        history = UndoRedoStack()
        nextMoveID = 1
        newDeal(number: dealNumber)
    }

    public var layout: LayoutMap {
        LayoutMap(
            talon: [Self.talonIndex],
            foundations: [Self.foundationIndex],
            special: [Self.rowIndex]
        )
    }

    public mutating func dealFresh(seed: UInt64, number: Int) {
        var deck = Deck.standard()
        var rng = SeededRNG(seed: seed)
        rng.shuffle(&deck)
        var piles = [
            Pile(id: Self.rowIndex, kind: .tableau, label: "Row"),
            Pile(id: Self.foundationIndex, kind: .foundation, label: "Discard"),
            Pile(id: Self.talonIndex, kind: .talon, label: "Stock")
        ]
        for _ in 0..<3 {
            var card = deck.removeLast()
            card.faceUp = true
            piles[Self.rowIndex].cards.append(card)
        }
        piles[Self.talonIndex].cards = deck.map { card in
            var dealt = card
            dealt.faceUp = false
            return dealt
        }
        state = GameState(piles: piles, seed: seed, dealNumber: number, round: 1, maxRounds: 1)
        recomputeScore()
    }

    public func canDealStock() -> Bool {
        !state.piles[Self.talonIndex].cards.isEmpty
    }

    public mutating func performStockDeal() {
        guard !state.piles[Self.talonIndex].cards.isEmpty else { return }
        var card = state.piles[Self.talonIndex].cards.removeLast()
        card.faceUp = true
        state.piles[Self.rowIndex].cards.append(card)
        recomputeScore()
    }

    public func proposedMoves() -> [Move] {
        let row = state.piles[Self.rowIndex].cards
        var moves: [Move] = []
        for index in row.indices {
            for distance in [1, 3] {
                let destination = index - distance
                guard destination >= 0 else { continue }
                let moving = row[index]
                let covered = row[destination]
                guard moving.suit == covered.suit || moving.rank == covered.rank else { continue }
                let rankBonus = moving.rank == covered.rank ? 40 : 0
                moves.append(Move(
                    action: .accordion(fromIndex: index, toIndex: destination),
                    label: "Move \(moving.displayName) onto \(covered.displayName)",
                    hintScore: (distance == 3 ? 620 : 520) + rankBonus
                ))
            }
        }
        if canDealStock() {
            moves.append(Move(action: .stockDeal, label: "Deal a card", hintScore: 40))
        }
        return moves
    }

    public mutating func performProposed(_ move: Move) {
        switch move.action {
        case .stockDeal:
            performStockDeal()
        case .accordion(let fromIndex, let toIndex):
            var row = state.piles[Self.rowIndex].cards
            guard row.indices.contains(fromIndex), row.indices.contains(toIndex), toIndex < fromIndex else { return }
            let moving = row.remove(at: fromIndex)
            let covered = row.remove(at: toIndex)
            var discarded = covered
            discarded.faceUp = true
            state.piles[Self.foundationIndex].cards.append(discarded)
            row.insert(moving, at: toIndex)
            state.piles[Self.rowIndex].cards = row
            recomputeScore()
        default:
            break
        }
    }

    public func isWonState() -> Bool {
        state.piles[Self.rowIndex].cards.count == 1 && state.piles[Self.talonIndex].cards.isEmpty
    }

    private mutating func recomputeScore() {
        state.score = state.piles[Self.foundationIndex].cards.count
    }
}

import Foundation

/// Tableau solitaires that share a stock, a waste, foundations, and columns.
/// Spider, FreeCell, and Canfield are the same shape with different deal and build rules.
public enum TableauVariant: String, Codable, Sendable, CaseIterable, Identifiable {
    case klondike
    case klondikeDraw3
    case freecell
    case spider1
    case spider2
    case spider4
    case yukon
    case bakersDozen
    case fortyThieves
    case canfield
    case halfKlondike
    case vegasKlondike
    case casinoKlondike
    case trigon
    case thumbAndPouch
    case chinaman
    case whitehead
    case smokey
    case eastcliff
    case easthaven
    case westcliff
    case westhaven
    case gypsy

    public var id: String { metadata.id }

    public var metadata: GameMetadata {
        switch self {
        case .klondike:
            GameMetadata(
                id: "klondike",
                name: "Klondike",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Deal seven columns, one more card in each. Build down by alternate color. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card from the stock. The waste may be turned unlimited times.",
                decks: 1
            )
        case .klondikeDraw3:
            GameMetadata(
                id: "klondike-draw3",
                name: "Klondike (Draw 3)",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Klondike dealt the same way, but the stock turns three cards at a time. Only the top waste card is in play. The waste may be turned unlimited times.",
                decks: 1
            )
        case .freecell:
            GameMetadata(
                id: "freecell",
                name: "FreeCell",
                category: "FreeCell type",
                difficulty: .medium,
                rulesSummary: "All cards are dealt face up into eight columns. Four free cells each hold one card. Build down by alternate color. Move a sequence when the free cells and empty columns can hold it. Foundations build up by suit from the Ace. Any card may fill an empty column.",
                decks: 1
            )
        case .spider1:
            GameMetadata(
                id: "spider-1",
                name: "Spider (1 Suit)",
                category: "Spider type",
                difficulty: .easy,
                rulesSummary: "Two decks of Spades, ten columns. Build down regardless of suit. Only a same-suit sequence may move. A King-to-Ace run of one suit leaves the table. Deal a new row when no column is empty.",
                decks: 2
            )
        case .spider2:
            GameMetadata(
                id: "spider-2",
                name: "Spider (2 Suits)",
                category: "Spider type",
                difficulty: .medium,
                rulesSummary: "Spider played with Hearts and Spades. Build down by rank. Move only a same-suit sequence. Completed King-to-Ace suits are removed. Deal a row only when every column has a card.",
                decks: 2
            )
        case .spider4:
            GameMetadata(
                id: "spider-4",
                name: "Spider (4 Suits)",
                category: "Spider type",
                difficulty: .hard,
                rulesSummary: "Classic Spider with two full decks. Build down by rank and move only same-suit sequences. Eight completed suits win the game. The stock deals one card to every column.",
                decks: 2
            )
        case .yukon:
            GameMetadata(
                id: "yukon",
                name: "Yukon",
                category: "Yukon type",
                difficulty: .medium,
                rulesSummary: "Seven columns. The face-up card you grab brings every card on top of it, even when they are not in sequence. The grabbed card must build down by alternate color. Empty columns take a King. Foundations build up by suit from the Ace. There is no stock.",
                decks: 1
            )
        case .bakersDozen:
            GameMetadata(
                id: "bakers-dozen",
                name: "Baker's Dozen",
                category: "Baker's Dozen type",
                difficulty: .medium,
                rulesSummary: "Thirteen columns of four face-up cards. Kings are moved under the other cards in their column. Build down by rank, one card at a time. Empty columns stay empty. Foundations build up by suit from the Ace.",
                decks: 1
            )
        case .fortyThieves:
            GameMetadata(
                id: "forty-thieves",
                name: "Forty Thieves",
                category: "Forty Thieves type",
                difficulty: .veryHard,
                rulesSummary: "Two decks, ten columns of four face-up cards. Build down by suit, one card at a time. Any card may fill an empty column. Eight foundations build up by suit from the Ace. Draw one card. No redeal.",
                decks: 2
            )
        case .canfield:
            GameMetadata(
                id: "canfield",
                name: "Canfield",
                category: "Canfield type",
                difficulty: .hard,
                rulesSummary: "The first card sets the foundation base. Thirteen cards form the reserve. Four tableau cards build down by alternate color, wrapping from Ace to King. Move one card, or a whole column when it is a proper sequence. Empty columns refill from the reserve. Draw three, with unlimited redeals.",
                decks: 1
            )
        case .halfKlondike:
            GameMetadata(
                id: "half-klondike",
                name: "Half Klondike",
                category: "Klondike type",
                difficulty: .easy,
                rulesSummary: "Klondike played on four columns. Build down by alternate color. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card. The waste may be turned unlimited times.",
                decks: 1
            )
        case .vegasKlondike:
            GameMetadata(
                id: "vegas-klondike",
                name: "Vegas Klondike",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Klondike with a single pass through the stock. The score starts at minus the deck and pays 5 for every card built on a foundation. Build down by alternate color. Empty columns take a King. No redeal.",
                decks: 1
            )
        case .casinoKlondike:
            GameMetadata(
                id: "casino-klondike",
                name: "Casino Klondike",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Vegas scoring with two redeals, three passes in all. Build down by alternate color. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card.",
                decks: 1
            )
        case .trigon:
            GameMetadata(
                id: "trigon",
                name: "Trigon",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Klondike dealt in the usual triangle. Build down by suit, and move a same-suit sequence. Empty columns take a King. Foundations build up by suit from the Ace. Draw one card. The waste may be turned unlimited times.",
                decks: 1
            )
        case .thumbAndPouch:
            GameMetadata(
                id: "thumb-and-pouch",
                name: "Thumb and Pouch",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Klondike dealt in the usual triangle. Build down by rank in any other suit, never the same suit. Any card may fill an empty column. Foundations build up by suit from the Ace. Draw one card. No redeal.",
                decks: 1
            )
        case .chinaman:
            GameMetadata(
                id: "chinaman",
                name: "Chinaman",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Thumb and Pouch dealt the same way, but the stock turns three cards and empty columns take a King. The waste may be turned once more, for two passes in all.",
                decks: 1
            )
        case .whitehead:
            GameMetadata(
                id: "whitehead",
                name: "Whitehead",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "All seven columns are dealt face up. Build down by color. Only a same-suit sequence may move. Any card may fill an empty column. Foundations build up by suit from the Ace. Draw one card. No redeal.",
                decks: 1
            )
        case .smokey:
            GameMetadata(
                id: "smokey",
                name: "Smokey",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Whitehead, except empty columns take a King and the waste may be turned twice more, for three passes in all.",
                decks: 1
            )
        case .eastcliff:
            GameMetadata(
                id: "eastcliff",
                name: "Eastcliff",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Seven columns of three cards, the last face up. Build down by alternate color. Any card may fill an empty column. Foundations build up by suit from the Ace. Draw one card. No redeal.",
                decks: 1
            )
        case .easthaven:
            GameMetadata(
                id: "easthaven",
                name: "Easthaven",
                category: "Klondike type",
                difficulty: .medium,
                rulesSummary: "Eastcliff without a waste pile. The stock deals one face-up card onto every column, including an empty one. Build down by alternate color. Any card may fill an empty column. No redeal.",
                decks: 1
            )
        case .westcliff:
            GameMetadata(
                id: "westcliff",
                name: "Westcliff",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Ten columns of three cards, the last face up. Build down by alternate color. Any card may fill an empty column. Foundations build up by suit from the Ace, and a card placed there stays. Draw one card. No redeal.",
                decks: 1
            )
        case .westhaven:
            GameMetadata(
                id: "westhaven",
                name: "Westhaven",
                category: "Klondike type",
                difficulty: .hard,
                rulesSummary: "Westcliff without a waste pile. The stock deals one face-up card onto every column. Foundations build up by suit from the Ace, and a card placed there stays. No redeal.",
                decks: 1
            )
        case .gypsy:
            GameMetadata(
                id: "gypsy",
                name: "Gypsy",
                category: "Gypsy type",
                difficulty: .medium,
                rulesSummary: "Two decks and eight columns of three cards, the last face up. Build down by alternate color. Any card may fill an empty column. Eight foundations build up by suit from the Ace. The stock deals one face-up card onto every column. No redeal.",
                decks: 2
            )
        }
    }

    var cardCount: Int {
        switch self {
        case .spider1, .spider2, .spider4, .fortyThieves, .gypsy: 104
        default: 52
        }
    }

    var spec: TableauSpec {
        switch self {
        case .klondike:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: -1,
                build: .alternate, group: .run, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .klondikeDraw3:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 3, hasStock: true, hasWaste: true, maxRounds: -1,
                build: .alternate, group: .run, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .freecell:
            TableauSpec(
                columns: 8, freeCells: 4, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 0, hasStock: false, hasWaste: false, maxRounds: 1,
                build: .alternate, group: .freeCell, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .freecell
            )
        case .spider1:
            spiderSpec(suits: 1)
        case .spider2:
            spiderSpec(suits: 2)
        case .spider4:
            spiderSpec(suits: 4)
        case .yukon:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 0, hasStock: false, hasWaste: false, maxRounds: 1,
                build: .alternate, group: .yukon, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .yukon
            )
        case .bakersDozen:
            TableauSpec(
                columns: 13, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 0, hasStock: false, hasWaste: false, maxRounds: 1,
                build: .anySuit, group: .single, empty: .none, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .bakersDozen
            )
        case .fortyThieves:
            TableauSpec(
                columns: 10, freeCells: 0, reserves: 0, foundations: 8, foundationCopies: 2,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: 1,
                build: .sameSuit, group: .single, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .fortyThieves
            )
        case .canfield:
            TableauSpec(
                columns: 4, freeCells: 0, reserves: 1, foundations: 4, foundationCopies: 1,
                drawCount: 3, hasStock: true, hasWaste: true, maxRounds: -1,
                build: .alternate, group: .canfield, empty: .any, wrap: true,
                spiderRemove: false, autoFillReserve: true, moveOffFoundation: true, deal: .canfield
            )
        case .halfKlondike:
            klondikeSpec(columns: 4, drawCount: 1, maxRounds: -1)
        case .vegasKlondike:
            klondikeSpec(columns: 7, drawCount: 1, maxRounds: 1, score: .casino)
        case .casinoKlondike:
            klondikeSpec(columns: 7, drawCount: 1, maxRounds: 3, score: .casino)
        case .trigon:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: -1,
                build: .sameSuit, group: .run, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .thumbAndPouch:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: 1,
                build: .otherSuit, group: .run, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .chinaman:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 3, hasStock: true, hasWaste: true, maxRounds: 2,
                build: .otherSuit, group: .run, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondike
            )
        case .whitehead:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: 1,
                build: .sameColor, group: .sameSuitRun, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondikeFaceUp
            )
        case .smokey:
            TableauSpec(
                columns: 7, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
                drawCount: 1, hasStock: true, hasWaste: true, maxRounds: 3,
                build: .sameColor, group: .sameSuitRun, empty: .kings, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true, deal: .klondikeFaceUp
            )
        case .eastcliff:
            rowSpec(columns: 7, waste: true, moveOffFoundation: true)
        case .easthaven:
            rowSpec(columns: 7, waste: false, moveOffFoundation: true)
        case .westcliff:
            rowSpec(columns: 10, waste: true, moveOffFoundation: false)
        case .westhaven:
            rowSpec(columns: 10, waste: false, moveOffFoundation: false)
        case .gypsy:
            TableauSpec(
                columns: 8, freeCells: 0, reserves: 0, foundations: 8, foundationCopies: 2,
                drawCount: 1, hasStock: true, hasWaste: false, maxRounds: 1,
                build: .alternate, group: .run, empty: .any, wrap: false,
                spiderRemove: false, autoFillReserve: false, moveOffFoundation: true,
                deal: .fixedRows(faceDown: 2), stock: .dealRow
            )
        }
    }

    private func klondikeSpec(columns: Int, drawCount: Int, maxRounds: Int, score: TableauSpec.ScoreStyle = .foundations) -> TableauSpec {
        TableauSpec(
            columns: columns, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
            drawCount: drawCount, hasStock: true, hasWaste: true, maxRounds: maxRounds,
            build: .alternate, group: .run, empty: .kings, wrap: false,
            spiderRemove: false, autoFillReserve: false, moveOffFoundation: true,
            deal: .klondike, score: score
        )
    }

    /// Eastcliff shape: two face-down rows and one face-up row.
    private func rowSpec(columns: Int, waste: Bool, moveOffFoundation: Bool) -> TableauSpec {
        TableauSpec(
            columns: columns, freeCells: 0, reserves: 0, foundations: 4, foundationCopies: 1,
            drawCount: 1, hasStock: true, hasWaste: waste, maxRounds: 1,
            build: .alternate, group: .run, empty: .any, wrap: false,
            spiderRemove: false, autoFillReserve: false, moveOffFoundation: moveOffFoundation,
            deal: .fixedRows(faceDown: 2), stock: waste ? .waste : .dealRow
        )
    }

    private func spiderSpec(suits: Int) -> TableauSpec {
        TableauSpec(
            columns: 10, freeCells: 0, reserves: 0, foundations: 8, foundationCopies: 1,
            drawCount: 1, hasStock: true, hasWaste: false, maxRounds: 1,
            build: .anySuit, group: .sameSuitRun, empty: .any, wrap: false,
            spiderRemove: true, autoFillReserve: false, moveOffFoundation: false,
            deal: .spider, stock: .spider, spiderSuits: suits
        )
    }

    var layout: LayoutMap {
        spec.makeLayout().layout
    }
}

struct TableauSpec: Sendable, Equatable {
    enum Build: Sendable, Equatable { case alternate, sameSuit, anySuit, sameColor, otherSuit }
    enum Group: Sendable, Equatable { case run, sameSuitRun, yukon, freeCell, canfield, single }
    enum EmptyPolicy: Sendable, Equatable { case any, kings, none }
    enum Deal: Sendable, Equatable {
        case klondike
        /// Klondike triangle with every card face up. Whitehead deals this way.
        case klondikeFaceUp
        /// `faceDown` full rows, then one face-up row. Eastcliff, Easthaven, and Gypsy.
        case fixedRows(faceDown: Int)
        case freecell
        case yukon
        case spider
        case fortyThieves
        case bakersDozen
        case canfield
    }
    /// How a click on the stock behaves after the opening deal.
    enum StockPlay: Sendable, Equatable {
        case waste
        case dealRow
        case spider
        case none
    }
    enum ScoreStyle: Sendable, Equatable {
        /// One point for each card on a foundation.
        case foundations
        /// Vegas: the deck is bought for its length, and each foundation card pays 5.
        case casino
    }

    var columns: Int
    var freeCells: Int
    var reserves: Int
    var foundations: Int
    var foundationCopies: Int
    var drawCount: Int
    var hasStock: Bool
    var hasWaste: Bool
    var maxRounds: Int
    var build: Build
    var group: Group
    var empty: EmptyPolicy
    var wrap: Bool
    var spiderRemove: Bool
    var autoFillReserve: Bool
    var moveOffFoundation: Bool
    var deal: Deal
    var stock: StockPlay = .waste
    var score: ScoreStyle = .foundations
    var spiderSuits: Int = 4

    var suitMatch: RulePrimitives.SuitMatch {
        switch build {
        case .alternate: .alternateColor
        case .sameSuit: .sameSuit
        case .anySuit: .anySuit
        case .sameColor: .sameColor
        case .otherSuit: .otherSuit
        }
    }

    func makeDeck() -> [Card] {
        if deal == .spider {
            return Deck.spider(suitCount: spiderSuits)
        }
        let copies = foundations > 4 ? 2 : 1
        return Deck.standard(copies: copies)
    }

    func makeLayout() -> (piles: [Pile], layout: LayoutMap) {
        var piles: [Pile] = []
        func add(_ kind: PileKind, _ label: String, suit: Suit? = nil) -> Int {
            let id = piles.count
            piles.append(Pile(id: id, kind: kind, label: label, suit: suit))
            return id
        }
        let talon = [add(.talon, "Stock")]
        let waste = [add(.waste, "Waste")]
        var cells: [Int] = []
        for index in 0..<freeCells {
            cells.append(add(.freeCell, "Free Cell \(index + 1)"))
        }
        var reserveIDs: [Int] = []
        if reserves > 0 {
            reserveIDs.append(add(.reserve, "Reserve"))
        }
        var foundationIDs: [Int] = []
        for index in 0..<foundations {
            let suit = spiderRemove ? nil : Suit(rawValue: index / max(1, foundationCopies))
            let label = suit.map { "Foundation \($0.name)" } ?? "Foundation \(index + 1)"
            foundationIDs.append(add(.foundation, label, suit: suit))
        }
        var columnsIDs: [Int] = []
        for index in 0..<columns {
            columnsIDs.append(add(.tableau, "Column \(index + 1)"))
        }
        let layout = LayoutMap(
            talon: talon,
            waste: waste,
            foundations: foundationIDs,
            tableau: columnsIDs,
            freeCells: cells,
            reserves: reserveIDs
        )
        return (piles, layout)
    }
}

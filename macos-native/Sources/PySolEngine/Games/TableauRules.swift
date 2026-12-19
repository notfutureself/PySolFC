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
        }
    }

    var cardCount: Int {
        switch self {
        case .spider1, .spider2, .spider4, .fortyThieves: 104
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
        }
    }

    private func spiderSpec(suits: Int) -> TableauSpec {
        TableauSpec(
            columns: 10, freeCells: 0, reserves: 0, foundations: 8, foundationCopies: 1,
            drawCount: 1, hasStock: true, hasWaste: false, maxRounds: 1,
            build: .anySuit, group: .sameSuitRun, empty: .any, wrap: false,
            spiderRemove: true, autoFillReserve: false, moveOffFoundation: false,
            deal: .spider, spiderSuits: suits
        )
    }

    var layout: LayoutMap {
        spec.makeLayout().layout
    }
}

struct TableauSpec: Sendable, Equatable {
    enum Build: Sendable, Equatable { case alternate, sameSuit, anySuit }
    enum Group: Sendable, Equatable { case run, sameSuitRun, yukon, freeCell, canfield, single }
    enum EmptyPolicy: Sendable, Equatable { case any, kings, none }
    enum Deal: Sendable, Equatable { case klondike, freecell, yukon, spider, fortyThieves, bakersDozen, canfield }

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
    var spiderSuits: Int = 4

    var suitMatch: RulePrimitives.SuitMatch {
        switch build {
        case .alternate: .alternateColor
        case .sameSuit: .sameSuit
        case .anySuit: .anySuit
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

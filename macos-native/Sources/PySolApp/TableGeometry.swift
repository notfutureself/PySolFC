import CoreGraphics
import PySolEngine

struct CardFrame: Identifiable, Equatable {
    var cardID: Int
    var pile: Int
    var index: Int
    var count: Int
    var rect: CGRect
    var z: Double
    var id: Int { cardID }
}

struct SlotFrame: Identifiable, Equatable {
    var pile: Int
    var rect: CGRect
    var kind: PileKind
    var z: Double
    var id: Int { pile }
}

enum TableHit: Equatable {
    case card(CardFrame)
    case slot(SlotFrame)

    var pile: Int {
        switch self {
        case .card(let frame): frame.pile
        case .slot(let slot): slot.pile
        }
    }
}

struct TableGeometry: Equatable {
    var slots: [SlotFrame]
    var cards: [CardFrame]
    var size: CGSize

    func hit(_ point: CGPoint, slop: CGFloat = 0) -> TableHit? {
        let cards = cards.sorted { $0.z > $1.z }
        if let card = cards.first(where: { $0.rect.insetBy(dx: -slop, dy: -slop).contains(point) }) {
            return .card(card)
        }
        let slots = slots.sorted { $0.z > $1.z }
        if let slot = slots.first(where: { $0.rect.insetBy(dx: -slop, dy: -slop).contains(point) }) {
            return .slot(slot)
        }
        return nil
    }

    static func build(game: PlayableGame) -> TableGeometry {
        switch game.metadata.id {
        case "pyramid", "relaxed-pyramid", "giza", "apophis":
            return pyramid(game)
        case "tripeaks", "tripeaks-open":
            return tripeaks(game)
        case "accordion", "relaxed-accordion", "23-skidoo", "accordion-2":
            return accordion(game)
        case "monte-carlo":
            return grid(game, columns: 5)
        case "fourteen":
            return grid(game, columns: 6)
        case "elevens":
            return grid(game, columns: 3)
        case "tens":
            return grid(game, columns: 7)
        case "black-hole":
            return grid(game, columns: 5)
        case "all-in-a-row":
            return grid(game, columns: 7)
        case "royal-marriage":
            return marriage(game)
        case "montana", "spaces", "station":
            return grid(game, columns: 13)
        case "blue-moon", "red-moon":
            return grid(game, columns: 14)
        case "carpet":
            return grid(game, columns: 5)
        case "clock", "relaxed-clock":
            return grid(game, columns: 4)
        default:
            return columns(game)
        }
    }

    private static func columns(_ game: PlayableGame) -> TableGeometry {
        var builder = Builder(game: game)
        let layout = game.layout
        var left: [Int] = []
        if game.presentsStock { left.append(contentsOf: layout.talon) }
        if game.presentsWaste { left.append(contentsOf: layout.waste) }
        left.append(contentsOf: layout.freeCells)
        left.append(contentsOf: layout.reserves)
        let right = layout.foundations
        let rowSlots = max(layout.tableau.count, left.count + right.count, 1)
        let top = CardMetrics.margin
        for (offset, pile) in left.enumerated() {
            builder.placeSingle(pile: pile, column: offset, y: top, z: 2)
        }
        let rightStart = rowSlots - right.count
        for (offset, pile) in right.enumerated() {
            builder.placeSingle(pile: pile, column: rightStart + offset, y: top, z: 2)
        }
        let columnY = top + CardMetrics.height + 28
        let columnOffset = max(0, (rowSlots - layout.tableau.count) / 2)
        for (offset, pile) in layout.tableau.enumerated() {
            builder.placeColumn(pile: pile, column: columnOffset + offset, y: columnY)
        }
        return builder.finish(minWidth: CardMetrics.margin * 2 + CGFloat(rowSlots) * CardMetrics.step - CardMetrics.gap)
    }

    /// Pyramid rows match `PyramidGame.position`: row 0 is the apex.
    private static func pyramid(_ game: PlayableGame) -> TableGeometry {
        var builder = Builder(game: game)
        let maxColumns = 7
        let rowStep = CardMetrics.height * 0.46
        for pile in game.layout.special {
            guard let position = PyramidGame.position(ofPile: pile) else { continue }
            let rowCount = position.row + 1
            let rowWidth = CGFloat(rowCount) * CardMetrics.width + CGFloat(position.row) * CardMetrics.gap
            let total = CGFloat(maxColumns) * CardMetrics.width + CGFloat(maxColumns - 1) * CardMetrics.gap
            let x = CardMetrics.margin + (total - rowWidth) / 2 + CGFloat(position.column) * CardMetrics.step
            let y = CardMetrics.margin + CGFloat(position.row) * rowStep
            builder.placeSingle(pile: pile, origin: CGPoint(x: x, y: y), z: Double(position.row + 1))
        }
        let footY = CardMetrics.margin + 6 * rowStep + CardMetrics.height + 16
        let total = CGFloat(maxColumns) * CardMetrics.width + CGFloat(maxColumns - 1) * CardMetrics.gap
        if game.layout.reserves.isEmpty {
            let stockX = CardMetrics.margin + total / 2 - CardMetrics.step
            builder.placeSingle(pile: PyramidGame.talonIndex, origin: CGPoint(x: stockX, y: footY), z: 20)
            builder.placeSingle(pile: PyramidGame.wasteIndex, origin: CGPoint(x: stockX + CardMetrics.step, y: footY), z: 20)
            builder.placeSingle(
                pile: PyramidGame.foundationIndex,
                origin: CGPoint(x: stockX + CardMetrics.step * 2.4, y: footY),
                z: 20
            )
        } else {
            if game.presentsStock {
                builder.placeSingle(
                    pile: PyramidGame.talonIndex,
                    origin: CGPoint(x: CardMetrics.margin, y: footY),
                    z: 20
                )
            }
            for pile in game.layout.foundations {
                builder.placeSingle(pile: pile, origin: CGPoint(x: total - CardMetrics.width, y: footY), z: 20)
            }
            let reserveY = game.metadata.id == "giza" ? footY + CardMetrics.height + 12 : footY
            let reserveColumn = game.metadata.id == "apophis" ? 1 : 0
            for (offset, pile) in game.layout.reserves.enumerated() {
                builder.placeColumn(pile: pile, column: reserveColumn + offset, y: reserveY)
            }
        }
        return builder.finish(minWidth: total + CardMetrics.margin * 2)
    }

    /// TriPeaks coordinates follow PySol's row placement: three peaks, then 6, 9, and 10 cards.
    private static func tripeaks(_ game: PlayableGame) -> TableGeometry {
        var builder = Builder(game: game)
        let places = peakPlaces()
        for (offset, pile) in game.layout.special.enumerated() where offset < places.count {
            let place = places[offset]
            let origin = CGPoint(
                x: CardMetrics.margin + place.x * CardMetrics.width,
                y: CardMetrics.margin + place.y * CardMetrics.height
            )
            builder.placeSingle(pile: pile, origin: origin, z: place.y * 10 + 1)
        }
        let footY = CardMetrics.margin + 2.5 * CardMetrics.height + 16
        builder.placeSingle(pile: TriPeaksGame.talonIndex, origin: CGPoint(x: CardMetrics.margin, y: footY), z: 40)
        builder.placeSingle(
            pile: TriPeaksGame.wasteIndex,
            origin: CGPoint(x: CardMetrics.margin + CardMetrics.step, y: footY),
            z: 40
        )
        return builder.finish(minWidth: CardMetrics.margin * 2 + 10 * CardMetrics.width)
    }

    private static func peakPlaces() -> [CGPoint] {
        var places: [CGPoint] = []
        for index in 0..<3 {
            places.append(CGPoint(x: 1.5 + CGFloat(index) * 3, y: 0))
        }
        for x in [CGFloat(1), 2, 4, 5, 7, 8] {
            places.append(CGPoint(x: x, y: 0.5))
        }
        for index in 0..<9 {
            places.append(CGPoint(x: 0.5 + CGFloat(index), y: 1))
        }
        for index in 0..<10 {
            places.append(CGPoint(x: CGFloat(index), y: 1.5))
        }
        return places
    }

    private static func accordion(_ game: PlayableGame) -> TableGeometry {
        var builder = Builder(game: game)
        let top = CardMetrics.margin
        builder.placeSingle(pile: AccordionGame.talonIndex, origin: CGPoint(x: CardMetrics.margin, y: top), z: 2)
        builder.placeSingle(
            pile: AccordionGame.foundationIndex,
            origin: CGPoint(x: CardMetrics.margin + CardMetrics.step, y: top),
            z: 2
        )
        let rowY = top + CardMetrics.height + 24
        guard game.state.piles.indices.contains(AccordionGame.rowIndex) else {
            return builder.finish(minWidth: CardMetrics.margin * 2 + CardMetrics.step)
        }
        let row = game.state.piles[AccordionGame.rowIndex].cards
        let expose: CGFloat = 34
        if row.isEmpty {
            builder.placeSingle(
                pile: AccordionGame.rowIndex,
                origin: CGPoint(x: CardMetrics.margin, y: rowY),
                z: 1
            )
        } else {
            for (index, card) in row.enumerated() {
                let rect = CGRect(
                    x: CardMetrics.margin + CGFloat(index) * expose,
                    y: rowY,
                    width: CardMetrics.width,
                    height: CardMetrics.height
                )
                builder.cards.append(CardFrame(
                    cardID: card.id,
                    pile: AccordionGame.rowIndex,
                    index: index,
                    count: 1,
                    rect: rect,
                    z: Double(index + 1)
                ))
            }
            builder.slots.append(SlotFrame(
                pile: AccordionGame.rowIndex,
                rect: CGRect(x: CardMetrics.margin, y: rowY, width: CardMetrics.width, height: CardMetrics.height),
                kind: .tableau,
                z: 0
            ))
        }
        let width = CardMetrics.margin * 2 + max(CardMetrics.width, CGFloat(max(row.count - 1, 0)) * expose + CardMetrics.width)
        return builder.finish(minWidth: width)
    }

    /// Pairing grids: stock and reserves on the top row, tableau wrapped at `columns`.
    private static func grid(_ game: PlayableGame, columns: Int) -> TableGeometry {
        var builder = Builder(game: game)
        let layout = game.layout
        var left: [Int] = []
        if game.presentsStock { left.append(contentsOf: layout.talon) }
        if game.presentsWaste { left.append(contentsOf: layout.waste) }
        left.append(contentsOf: layout.reserves)
        let top = CardMetrics.margin
        for (offset, pile) in left.enumerated() {
            builder.placeSingle(pile: pile, column: offset, y: top, z: 2)
        }
        for (offset, pile) in layout.foundations.enumerated() {
            builder.placeSingle(pile: pile, column: columns + 1 + offset, y: top, z: 2)
        }
        let originY = top + CardMetrics.height + 36
        for (offset, pile) in layout.tableau.enumerated() {
            let column = offset % columns
            let row = offset / columns
            builder.placeColumn(
                pile: pile,
                column: column,
                y: originY + CGFloat(row) * (CardMetrics.height + 28)
            )
        }
        return builder.finish(minWidth: CardMetrics.margin * 2 + CGFloat(columns + 2) * CardMetrics.step)
    }

    /// Royal Marriage keeps one card in each place and closes gaps, so only the filled prefix is dealt across.
    private static func marriage(_ game: PlayableGame) -> TableGeometry {
        var builder = Builder(game: game)
        let top = CardMetrics.margin
        if let talon = game.layout.talon.first {
            builder.placeSingle(pile: talon, origin: CGPoint(x: CardMetrics.margin, y: top), z: 2)
        }
        if let foundation = game.layout.foundations.first {
            builder.placeSingle(
                pile: foundation,
                origin: CGPoint(x: CardMetrics.margin + CardMetrics.step, y: top),
                z: 2
            )
        }
        let rowY = top + CardMetrics.height + 24
        let expose: CGFloat = 28
        var shown = 0
        for pile in game.layout.tableau {
            guard game.state.piles.indices.contains(pile) else { continue }
            let cards = game.state.piles[pile].cards
            if cards.isEmpty {
                builder.slots.append(SlotFrame(
                    pile: pile,
                    rect: CGRect(x: 0, y: 0, width: 0, height: 0),
                    kind: .tableau,
                    z: 0
                ))
                continue
            }
            for (index, card) in cards.enumerated() {
                let rect = CGRect(
                    x: CardMetrics.margin + CGFloat(shown) * expose,
                    y: rowY,
                    width: CardMetrics.width,
                    height: CardMetrics.height
                )
                builder.cards.append(CardFrame(
                    cardID: card.id,
                    pile: pile,
                    index: index,
                    count: 1,
                    rect: rect,
                    z: Double(shown + 1)
                ))
                builder.slots.append(SlotFrame(pile: pile, rect: rect, kind: .tableau, z: 0))
            }
            shown += 1
        }
        let width = CardMetrics.margin * 2 + max(CardMetrics.width, CGFloat(max(shown - 1, 0)) * expose + CardMetrics.width)
        return builder.finish(minWidth: width)
    }
}

private struct Builder {
    var game: PlayableGame
    var slots: [SlotFrame] = []
    var cards: [CardFrame] = []

    mutating func placeSingle(pile: Int, column: Int, y: CGFloat, z: Double) {
        let x = CardMetrics.margin + CGFloat(column) * CardMetrics.step
        placeSingle(pile: pile, origin: CGPoint(x: x, y: y), z: z)
    }

    mutating func placeSingle(pile: Int, origin: CGPoint, z: Double) {
        guard game.state.piles.indices.contains(pile) else { return }
        let rect = CGRect(origin: origin, size: CardMetrics.size)
        let pileModel = game.state.piles[pile]
        slots.append(SlotFrame(pile: pile, rect: rect, kind: pileModel.kind, z: z))
        if let index = pileModel.cards.indices.last {
            let card = pileModel.cards[index]
            cards.append(CardFrame(
                cardID: card.id,
                pile: pile,
                index: index,
                count: 1,
                rect: rect,
                z: z + 0.5
            ))
        }
    }

    mutating func placeColumn(pile: Int, column: Int, y: CGFloat) {
        guard game.state.piles.indices.contains(pile) else { return }
        let x = CardMetrics.margin + CGFloat(column) * CardMetrics.step
        let pileModel = game.state.piles[pile]
        var cursor = y
        for (index, card) in pileModel.cards.enumerated() {
            let rect = CGRect(x: x, y: cursor, width: CardMetrics.width, height: CardMetrics.height)
            cards.append(CardFrame(
                cardID: card.id,
                pile: pile,
                index: index,
                count: pileModel.cards.count - index,
                rect: rect,
                z: Double(index + 1)
            ))
            if index < pileModel.cards.count - 1 {
                cursor += card.faceUp ? CardMetrics.fanUp : CardMetrics.fanDown
            }
        }
        let height = pileModel.cards.isEmpty ? CardMetrics.height : (cursor - y + CardMetrics.height)
        slots.append(SlotFrame(
            pile: pile,
            rect: CGRect(x: x, y: y, width: CardMetrics.width, height: height),
            kind: pileModel.kind,
            z: 0
        ))
    }

    func finish(minWidth: CGFloat) -> TableGeometry {
        var maxX = minWidth
        var maxY = CardMetrics.margin + CardMetrics.height
        for slot in slots {
            maxX = max(maxX, slot.rect.maxX + CardMetrics.margin)
            maxY = max(maxY, slot.rect.maxY + CardMetrics.margin)
        }
        for card in cards {
            maxX = max(maxX, card.rect.maxX + CardMetrics.margin)
            maxY = max(maxY, card.rect.maxY + CardMetrics.margin)
        }
        return TableGeometry(slots: slots, cards: cards, size: CGSize(width: maxX, height: maxY))
    }
}

import CoreGraphics
import Foundation
import Testing
import PySolEngine
@testable import PySolApp

@MainActor
@Test func spiderDragGathersTheCompletedSuitOnTheColumn() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-spider-gather-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.suitGatherPace = 1
    let planted = try plantedSpiderJoin()
    model.installGame(planted.game)
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)

    let geometry = model.layout(in: area)
    let ace = try #require(geometry.cards.first { $0.cardID == planted.ace })
    let destination = try #require(geometry.slots.first { $0.pile == planted.column })
    model.updateDrag(frame: ace, translation: CGSize(width: 18, height: 10))
    model.endDrag(
        at: CGPoint(x: destination.rect.midX + 16, y: destination.rect.maxY - 8),
        area: area
    )

    let housed = model.game.layout.foundations.reduce(0) { $0 + model.game.state.piles[$1].cards.count }
    #expect(housed == 13)
    #expect(model.game.state.score == 13)
    #expect(model.suitGather.count == 13)
    let xs = Set(model.suitGather.map { ($0.rect.minX * 10).rounded() })
    #expect(xs.count == 1)
    #expect(abs((model.suitGather.first?.rect.minX ?? 0) - destination.rect.minX) < 1)
    let aceFrame = try #require(model.suitGather.max { $0.index < $1.index })
    #expect(aceFrame.cardID == planted.ace)
    #expect(aceFrame.rect.minY == model.suitGather.map(\.rect.minY).max())

    try await waitForSuitPile(model, column: planted.column, area: area)
    #expect(model.suitGather.count == 13)
    let piled = model.suitGather.map(\.rect.minY)
    #expect(piled.max()! - piled.min()! < 1)
    let columnTop = try #require(model.layout(in: area).slots.first { $0.pile == planted.column })
    #expect(abs((model.suitGather.first?.rect.minY ?? 0) - columnTop.rect.minY) < 1)
}

@MainActor
@Test func spiderGatherPilesAtTheTopOfTheColumn() async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-spider-gather-top-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.suitGatherPace = 1
    model.setCardMotion(.overlap)
    let planted = try plantedSpiderDeal()
    model.installGame(planted)
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)
    model.dealStock()
    #expect(model.suitGather.count == 13)
    let column = try #require(model.game.layout.tableau.first)
    try await waitForSuitPile(model, column: column, area: area)
    let ys = model.suitGather.map(\.rect.minY)
    #expect((ys.max() ?? 1) - (ys.min() ?? 0) < 1)
    let slot = try #require(model.layout(in: area).slots.first { $0.pile == column })
    #expect(abs((ys.first ?? 0) - slot.rect.minY) < 1)
}

@MainActor
@Test func spiderStockDealGathersASuitThatCompletesWithoutADrag() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-spider-deal-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    model.suitGatherPace = 0.01
    model.setCardMotion(.overlap)
    let planted = try plantedSpiderDeal()
    model.installGame(planted)
    model.updateTableArea(CGSize(width: 1100, height: 800))
    #expect(model.canDealStock)
    model.dealStock()
    let housed = model.game.layout.foundations.reduce(0) { $0 + model.game.state.piles[$1].cards.count }
    #expect(housed == 13)
    #expect(model.suitGather.count == 13)
    let xs = Set(model.suitGather.map { ($0.rect.minX * 10).rounded() })
    #expect(xs.count == 1)
}

@MainActor
private func waitForSuitPile(_ model: AppModel, column: Int, area: CGSize) async throws {
    for _ in 0..<60 {
        let ys = model.suitGather.map(\.rect.minY)
        if model.suitGather.count == 13,
           let minY = ys.min(),
           let maxY = ys.max(),
           maxY - minY < 1,
           let slot = model.layout(in: area).slots.first(where: { $0.pile == column }),
           abs(minY - slot.rect.minY) < 1 {
            return
        }
        try await Task.sleep(for: .milliseconds(20))
    }
    Issue.record("completed suit did not gather at the top of the column")
}

private struct SpiderJoin {
    var game: PlayableGame
    var column: Int
    var ace: Int
}

private func plantedSpiderJoin() throws -> SpiderJoin {
    var game = try #require(GameCatalog.make(id: "spider-1", dealNumber: 2))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let tableau = game.layout.tableau
    var run: [Card] = []
    var nextID = 1
    for rank in Rank.allCases.reversed() where rank != .ace {
        run.append(Card(id: nextID, suit: .spades, rank: rank, faceUp: true))
        nextID += 1
    }
    game.state.piles[tableau[0]].cards = [Card(id: 90, suit: .spades, rank: .five, faceUp: true)] + run
    let ace = Card(id: 13, suit: .spades, rank: .ace, faceUp: true)
    game.state.piles[tableau[1]].cards = [ace]
    for column in tableau.dropFirst(2) {
        game.state.piles[column].cards = [Card(id: 100 + column, suit: .spades, rank: .nine, faceUp: true)]
    }
    game.state.won = false
    game.state.score = 0
    game.state.moveCount = 0
    return SpiderJoin(game: game, column: tableau[0], ace: ace.id)
}

private func plantedSpiderDeal() throws -> PlayableGame {
    var game = try #require(GameCatalog.make(id: "spider-1", dealNumber: 2))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let tableau = game.layout.tableau
    var nextID = 1
    var run: [Card] = []
    for rank in Rank.allCases.reversed() where rank != .ace {
        run.append(Card(id: nextID, suit: .spades, rank: rank, faceUp: true))
        nextID += 1
    }
    game.state.piles[tableau[0]].cards = run
    for column in tableau.dropFirst() {
        game.state.piles[column].cards = [Card(id: 100 + column, suit: .spades, rank: .eight, faceUp: true)]
    }
    let talon = try #require(game.layout.talon.first)
    // The row is dealt from the end of the stock, first card onto the first column.
    var stock: [Card] = []
    for column in tableau.dropFirst().reversed() {
        stock.append(Card(id: 200 + column, suit: .spades, rank: .seven, faceUp: false))
    }
    stock.append(Card(id: 13, suit: .spades, rank: .ace, faceUp: false))
    game.state.piles[talon].cards = stock
    game.state.won = false
    game.state.score = 0
    return game
}

import Foundation
import Testing
import PySolEngine
@testable import PySolApp

@MainActor
@Test func clickedHintFollowsTheSolverRouteWhenTheOptionIsOn() async throws {
    let (model, directory) = try hintModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try plantedHintDeal())
    #expect(model.solverAsHintAvailable == false)
    #expect(model.solverAsHint == false)

    try await solveCurrent(model)
    #expect(model.solverVerdict == .winnable)
    #expect(model.solverAsHintAvailable)
    #expect(model.solverAsHint == false)
    #expect(!model.hintRoute.isEmpty)

    let generic = model.game.hint()
    model.showHint()
    #expect(model.hintMove?.action == generic?.action)

    model.setSolverAsHint(true)
    #expect(model.solverAsHint)
    model.showHint()
    let first = try #require(model.hintRoute.first)
    #expect(model.hintMove?.action == first)

    try play(first, on: model)
    #expect(model.solverAsHint)
    #expect(model.hintRouteIndex == 1)
    model.showHint()
    if model.hintRoute.indices.contains(1) {
        #expect(model.hintMove?.action == model.hintRoute[1])
    }
}

@MainActor
@Test func leavingTheSolverRouteTurnsTheHintOptionOff() async throws {
    let (model, directory) = try hintModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.installGame(try plantedHintDeal())
    try await solveCurrent(model)
    model.setSolverAsHint(true)
    #expect(model.solverAsHint)

    let routeMove = try #require(model.hintRoute.first)
    let other = try #require(model.game.proposedMoves().first { $0.action != routeMove })
    try play(other.action, on: model)
    #expect(model.solverAsHint == false)
    #expect(model.solverAsHintAvailable == false)
    #expect(model.hintRoute.isEmpty)

    let generic = model.game.hint()
    model.showHint()
    #expect(model.hintMove?.action == generic?.action)
}

@MainActor
private func hintModel() throws -> (AppModel, URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-solver-hint-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return (AppModel(storeDirectory: directory), directory)
}

@MainActor
private func solveCurrent(_ model: AppModel) async throws {
    model.startManualSolver()
    for _ in 0..<400 {
        if !model.solverRunning { break }
        try await Task.sleep(for: .milliseconds(25))
    }
    #expect(model.solverRunning == false)
    #expect(model.solverVerdict == .winnable)
}

/// Ace and two of hearts can go home. The ace can also sit on the two, which leaves that route.
private func plantedHintDeal() throws -> PlayableGame {
    var game = try #require(GameCatalog.make(id: "russian-solitaire", dealNumber: 1))
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let tableau = game.layout.tableau
    game.state.piles[tableau[0]].cards = [Card(id: 1, suit: .hearts, rank: .ace, faceUp: true)]
    game.state.piles[tableau[1]].cards = [Card(id: 2, suit: .hearts, rank: .two, faceUp: true)]
    game.state.won = false
    game.state.moveCount = 0
    game.state.score = 0
    return game
}

@MainActor
private func play(_ action: MoveAction, on model: AppModel) throws {
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)
    switch action {
    case .stockDeal:
        model.dealStock()
    case .transfer(let from, let to, let count):
        let geometry = model.layout(in: area)
        let moving = model.game.state.piles[from].cards.suffix(count)
        let first = try #require(moving.first)
        let frame = try #require(geometry.cards.first { $0.cardID == first.id })
        let destination = try #require(geometry.slots.first { $0.pile == to })
        model.updateDrag(frame: frame, translation: .zero)
        model.endDrag(at: CGPoint(x: destination.rect.midX, y: destination.rect.midY), area: area)
        #expect(model.game.state.piles[to].cards.contains { $0.id == first.id } || model.game.state.won || housed(first.id, in: model))
    default:
        Issue.record("unexpected action \(action)")
    }
}

@MainActor
private func housed(_ cardID: Int, in model: AppModel) -> Bool {
    model.game.layout.foundations.contains { pile in
        model.game.state.piles[pile].cards.contains { $0.id == cardID }
    }
}

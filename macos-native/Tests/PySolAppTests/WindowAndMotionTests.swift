import Foundation
import Testing
import PySolEngine
@testable import PySolApp

@Test func toolbarSeamFollowsAnOpenSidebarAndLeavesAClosedOneAlone() {
    #expect(ToolbarSeam.sidebarEdge(columns: [
        CGRect(x: 0, y: 0, width: 250, height: 700),
        CGRect(x: 251, y: 0, width: 949, height: 700)
    ]) == 250)
    #expect(ToolbarSeam.sidebarEdge(columns: [
        CGRect(x: 0, y: 0, width: 220, height: 700),
        CGRect(x: 221, y: 0, width: 979, height: 700)
    ]) == 220)
    #expect(ToolbarSeam.sidebarEdge(columns: [
        CGRect(x: 0, y: 0, width: 320, height: 700),
        CGRect(x: 321, y: 0, width: 879, height: 700)
    ]) == 320)
    #expect(ToolbarSeam.sidebarEdge(columns: [
        CGRect(x: 0, y: 0, width: 1200, height: 700)
    ]) == nil)
    #expect(ToolbarSeam.sidebarEdge(columns: [
        CGRect(x: 0, y: 0, width: 8, height: 700),
        CGRect(x: 8, y: 0, width: 1192, height: 700)
    ]) == nil)

    #expect(ToolbarSeam.detailBackground(minX: 248, width: 952, edge: 250) == ToolbarSeam.Correction(minX: 250, width: 950))
    #expect(ToolbarSeam.detailBackground(minX: 218, width: 982, edge: 220) == ToolbarSeam.Correction(minX: 220, width: 980))
    #expect(ToolbarSeam.detailBackground(minX: 318, width: 882, edge: 320) == ToolbarSeam.Correction(minX: 320, width: 880))
    #expect(ToolbarSeam.detailBackground(minX: 250, width: 950, edge: 250) == nil)
    #expect(ToolbarSeam.detailBackground(minX: 0, width: 250, edge: 250) == nil)

    #expect(ToolbarSeam.divider(minX: 245, width: 5, edge: 250) == ToolbarSeam.Correction(minX: 250, width: 5))
    #expect(ToolbarSeam.divider(minX: 215, width: 5, edge: 220) == ToolbarSeam.Correction(minX: 220, width: 5))
    #expect(ToolbarSeam.divider(minX: 315, width: 5, edge: 320) == ToolbarSeam.Correction(minX: 320, width: 5))
    #expect(ToolbarSeam.divider(minX: 250, width: 5, edge: 250) == nil)

    #expect(TableTitlebarBand.showsStrip(sidebarOpen: false))
    #expect(TableTitlebarBand.showsStrip(sidebarOpen: true) == false)
    #expect(TableTitlebarBand.cropsToSidebar(minX: 0, width: 1200, edge: 250))
    #expect(TableTitlebarBand.cropsToSidebar(minX: 0, width: 1200, edge: 220))
    #expect(TableTitlebarBand.cropsToSidebar(minX: 0, width: 1200, edge: 320))
    #expect(TableTitlebarBand.cropsToSidebar(minX: 248, width: 952, edge: 250) == false)
    #expect(TableTitlebarBand.cropsToSidebar(minX: 0, width: 250, edge: 250) == false)
    #expect(TableTitlebarBand.cropsToSidebar(minX: 0, width: 1200, edge: nil) == false)
    #expect(TableTitlebarBand.hidesFill(minX: 250, width: 950, edge: 250))
    #expect(TableTitlebarBand.hidesFill(minX: 220, width: 980, edge: 220))
    #expect(TableTitlebarBand.hidesFill(minX: 318, width: 882, edge: 320))
    #expect(TableTitlebarBand.hidesFill(minX: 0, width: 250, edge: 250) == false)
    #expect(TableTitlebarBand.hidesFill(minX: 0, width: 1200, edge: 250) == false)
    #expect(TableTitlebarBand.hidesFill(minX: 0, width: 1200, edge: nil) == false)
    #expect(TableTitlebarBand.hidesLine(minX: 248, width: 5, edge: 250))
    #expect(TableTitlebarBand.hidesLine(minX: 0, width: 1200, edge: 250) == false)
    #expect(TableTitlebarBand.edge(fills: [(minX: 0, width: 270), (minX: 270, width: 1430)]) == 270)
    #expect(TableTitlebarBand.edge(fills: [(minX: 0, width: 237), (minX: 237, width: 882)]) == 237)
    #expect(TableTitlebarBand.edge(fills: [(minX: 0, width: 1700)]) == nil)
    #expect(TableTitlebarBand.edge(fills: []) == nil)
}

@Test func closingTheLastWindowDoesNotQuitAndCommandNDealsOnlyWhileItIsOpen() {
    #expect(GameWindowPolicy.quitsWhenLastWindowCloses == false)
    #expect(GameWindowPolicy.action(for: .commandN, gameWindowVisible: true) == .newDeal)
    #expect(GameWindowPolicy.action(for: .commandN, gameWindowVisible: false) == .reopen)
    #expect(GameWindowPolicy.action(for: .dock, gameWindowVisible: true) == .none)
    #expect(GameWindowPolicy.action(for: .dock, gameWindowVisible: false) == .reopen)
    #expect(GameWindowPolicy.action(for: .showGame, gameWindowVisible: true) == .reopen)
    #expect(GameWindowPolicy.action(for: .showGame, gameWindowVisible: false) == .reopen)
}

@Test func dryOverlapKeepsACoveredCardUntilTheHoldEndsAndFadeDoesNot() {
    let now = Date(timeIntervalSinceReferenceDate: 10_000)
    let covered = CardFrame(cardID: 1, pile: 0, index: 0, count: 1, rect: CGRect(x: 0, y: 0, width: 80, height: 110), z: 2.5)
    let arriving = CardFrame(cardID: 2, pile: 0, index: 1, count: 1, rect: CGRect(x: 1, y: 1, width: 80, height: 110), z: 2.5)
    let stayed = CardFrame(cardID: 4, pile: 2, index: 0, count: 1, rect: CGRect(x: 200, y: 0, width: 80, height: 110), z: 1)
    let elsewhere = CardFrame(cardID: 3, pile: 1, index: 0, count: 1, rect: CGRect(x: 400, y: 0, width: 80, height: 110), z: 1)
    let hold: TimeInterval = 0.70

    let overlap = CardMotionBoard.update(
        lingering: [],
        previous: [covered, stayed],
        current: [arriving, stayed],
        style: .overlap,
        now: now,
        hold: hold
    )
    #expect(overlap.map(\.frame.cardID) == [1])
    #expect(overlap.first?.until == now.addingTimeInterval(hold))

    let fade = CardMotionBoard.update(
        lingering: [],
        previous: [covered, stayed],
        current: [arriving, stayed],
        style: .fade,
        now: now,
        hold: hold
    )
    #expect(fade.isEmpty)

    let stillThere = CardMotionBoard.update(
        lingering: [],
        previous: [stayed],
        current: [CardFrame(cardID: 4, pile: 2, index: 0, count: 1, rect: CGRect(x: 210, y: 4, width: 90, height: 120), z: 1)],
        style: .overlap,
        now: now,
        hold: hold
    )
    #expect(stillThere.isEmpty)

    let apart = CardMotionBoard.update(
        lingering: [],
        previous: [covered],
        current: [elsewhere],
        style: .overlap,
        now: now,
        hold: hold
    )
    #expect(apart.isEmpty)

    let returned = CardMotionBoard.update(
        lingering: overlap,
        previous: [arriving],
        current: [covered, arriving],
        style: .overlap,
        now: now.addingTimeInterval(0.1),
        hold: hold
    )
    #expect(returned.contains { $0.frame.cardID == 1 } == false)

    let expired = LingeringCard(frame: covered, until: now.addingTimeInterval(-0.1))
    let dropped = CardMotionBoard.update(
        lingering: [expired],
        previous: [arriving, stayed],
        current: [arriving, stayed],
        style: .overlap,
        now: now,
        hold: hold
    )
    #expect(dropped.isEmpty)
    #expect(TableMotion.flightDuration == 0.52)
    #expect(TableMotion.flightHold == 0.70)
}

@MainActor
@Test func automaticHintsDefaultOnAndARequestedHintSurvivesTurningThemOff() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-hints-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    #expect(model.profile.automaticHints)
    #expect(model.profile.cardMotion == .fade)

    var found: (from: Int, to: Int, count: Int)?
    for _ in 0..<40 {
        if let move = model.legalMoves.first(where: { action in
            if case .transfer = action.action { return true }
            return false
        }) {
            if case .transfer(let from, let to, let count) = move.action {
                found = (from, to, count)
                break
            }
        }
        if model.canDealStock {
            model.dealStock()
        } else {
            model.newDeal()
        }
    }
    let move = try #require(found)
    model.selection = CardSelection(pile: move.from, index: 0, count: move.count)
    #expect(model.isDestination(pile: move.to, index: nil))
    model.setAutomaticHints(false)
    #expect(model.selection != nil)
    #expect(model.isDestination(pile: move.to, index: nil) == false)
    model.showHint()
    #expect(model.hintMove != nil)
    #expect(model.game.state.piles.indices.contains { model.isHinted(pile: $0, index: nil) })

    let saved = try GameStore(directory: directory).loadProfile()
    #expect(saved.automaticHints == false)
    #expect(saved.cardMotion == .fade)
    model.setCardMotion(.overlap)
    let written = try GameStore(directory: directory).loadProfile()
    #expect(written.automaticHints == false)
    #expect(written.cardMotion == .overlap)
    let reloaded = AppModel(storeDirectory: directory)
    #expect(reloaded.profile.automaticHints == false)
    #expect(reloaded.profile.cardMotion == .overlap)
    reloaded.setLanguage(.en)
    #expect(reloaded.text("settings.motionOverlap") == "Dry overlap")
    #expect(reloaded.text("settings.automaticHintsOff") == "Automatic hints off")
    reloaded.setLanguage(.ptBR)
    #expect(reloaded.text("settings.automaticHintsOff") == "Dicas automáticas desligadas")
    #expect(reloaded.text("settings.motionFade") == "Esmaecer")
    #expect(reloaded.text("settings.motionOverlap") == "Sobreposição seca")
    #expect(reloaded.text("menu.showGame") == "Mostrar o jogo")
}

@MainActor
@Test func dryOverlapLingersTheCoveredWasteCardAndANewDealClearsIt() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-motion-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let fade = AppModel(storeDirectory: directory)
    fade.dealStock()
    fade.dealStock()
    #expect(fade.lingeringFrames().isEmpty)

    let overlapDirectory = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-motion-overlap-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: overlapDirectory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: overlapDirectory) }
    let model = AppModel(storeDirectory: overlapDirectory)
    model.raiseDuration = 0.70
    model.setCardMotion(.overlap)
    // Klondike already has an opening waste card. The first draw covers it.
    model.dealStock()
    let waste = try #require(model.game.state.piles.first { $0.kind == .waste })
    let covered = try #require(waste.cards.dropLast().last)
    let lingered = model.lingeringFrames()
    #expect(lingered.map(\.cardID) == [covered.id])
    let drawn = model.layout(in: model.tableArea).cards
    #expect(drawn.contains { $0.cardID == covered.id } == false)
    #expect(drawn.contains { $0.cardID == waste.cards.last?.id } == true)

    model.undo()
    let afterUndo = model.lingeringFrames()
    let stock = try #require(model.game.state.piles.first { $0.kind == .talon })
    let wasteAgain = try #require(model.game.state.piles.first { $0.kind == .waste })
    #expect(afterUndo.count == 1)
    #expect(stock.cards.dropLast().contains { $0.id == afterUndo[0].cardID })
    #expect(model.layout(in: model.tableArea).cards.contains { $0.cardID == wasteAgain.cards.last?.id } == true)

    model.newDeal()
    #expect(model.lingeringFrames().isEmpty)

    model.dealStock()
    #expect(model.lingeringFrames().isEmpty == false)
    model.sweepLingering(at: Date().addingTimeInterval(2))
    #expect(model.lingeringFrames().isEmpty)
}

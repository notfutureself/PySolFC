import AppKit
import SwiftUI
import Testing
import PySolEngine
@testable import PySolApp

@MainActor
@Test func doubleClickFlightStaysSolidWithDryOverlap() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-klondike-overlap-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let model = AppModel(storeDirectory: directory)
    model.setCardMotion(.overlap)
    model.installGame(try plantedAceOverKing())
    model.columnVisibility = .detailOnly
    let window = hostTable(model)
    defer {
        window.contentViewController = nil
        window.close()
    }
    try await settleWindow(window)

    let before = model.layout(in: model.tableArea)
    let ace = try #require(before.cards.first { $0.cardID == 1 })
    let king = try #require(before.cards.first { $0.cardID == 13 })
    model.doubleClick(.card(ace))

    let flown = try #require(model.layout(in: model.tableArea).cards.first { $0.cardID == 1 })
    let held = model.presentationOffset(for: flown)
    #expect(hypot(held.width, held.height) > 20)
    #expect(model.game.state.piles[flown.pile].cards.last?.id == 1)

    try await Task.sleep(for: .milliseconds(180))
    window.layoutIfNeeded()
    window.displayIfNeeded()
    let image = try #require(windowListImage(window) ?? cacheImage(window))
    let markers = cardMarkers(in: window)
    let flying = try #require(markers.first { $0.name == "card.\(flown.pile).\(flown.index)" })
    let kingMarker = try #require(markers.first { $0.name == "card.\(king.pile).\(king.index)" })
    #expect(flying.frame.intersects(kingMarker.frame))
    let paper = samplePaper(image, window: window, marker: flying, dx: 36, dy: 28)
    #expect(paper.red > 0.94)
    #expect(paper.green > 0.94)
    #expect(paper.blue > 0.92)
    #expect(paper.red - paper.green < 0.05)
}

@MainActor
@Test func stockDrawFlipsOnTheStockThenSlidesToTheWaste() async throws {
    try await expectStockDraw(gameID: "klondike", drawCount: 1)
}

@MainActor
@Test func drawThreeStockCardsEachFlipAndSlideToTheWaste() async throws {
    try await expectStockDraw(gameID: "klondike-draw3", drawCount: 3)
}

@MainActor
private func expectStockDraw(gameID: String, drawCount: Int) async throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-stock-draw-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: directory) }

    let model = AppModel(storeDirectory: directory)
    model.setCardMotion(.overlap)
    model.stockFlightPace = 0.45
    model.installGame(try #require(GameCatalog.make(id: gameID, dealNumber: 1)))
    model.updateTableArea(CGSize(width: 1100, height: 800))

    let talon = try #require(model.game.layout.talon.first)
    let waste = try #require(model.game.layout.waste.first)
    let before = model.layout(in: model.tableArea)
    let stockRect = try #require(before.slots.first { $0.pile == talon }?.rect)
    let wasteRect = try #require(before.slots.first { $0.pile == waste }?.rect)
    let wasteBefore = model.game.state.piles[waste].cards.count
    let stockTop = try #require(model.game.state.piles[talon].cards.last)

    model.dealStock()
    #expect(model.game.state.piles[waste].cards.count == wasteBefore + drawCount)
    #expect(model.stockDealIDs.count == drawCount)

    var seenFlipOnStock = 0
    var seenSlide = 0
    var lastStarted = Set<Int>()
    let deadline = Date().addingTimeInterval(4)
    while Date() < deadline, !model.stockDealIDs.isEmpty || model.stockDeal.isEmpty && seenFlipOnStock == 0 {
        if let current = model.stockDeal.last {
            if !lastStarted.contains(current.cardID) {
                #expect(current.showingFace == false)
                #expect(near(current.rect, stockRect))
                lastStarted.insert(current.cardID)
            }
            if current.showingFace, near(current.rect, stockRect) {
                seenFlipOnStock += 1
            }
            let towardWaste = abs(current.rect.midX - wasteRect.midX) + 8 < abs(stockRect.midX - wasteRect.midX)
            if current.showingFace, towardWaste {
                seenSlide += 1
            }
        }
        if seenFlipOnStock >= drawCount, seenSlide >= drawCount, model.stockDealIDs.isEmpty {
            break
        }
        try await Task.sleep(for: .milliseconds(12))
        if model.stockDealIDs.isEmpty, seenFlipOnStock > 0 {
            break
        }
    }

    #expect(seenFlipOnStock >= 1)
    #expect(seenSlide >= 1)
    #expect(lastStarted.count == drawCount)
    #expect(model.stockDeal.isEmpty)
    #expect(model.stockDealIDs.isEmpty)

    let after = model.layout(in: model.tableArea)
    let wasteCards = after.cards.filter { $0.pile == waste }
    #expect(wasteCards.count == 1)
    #expect(near(wasteCards[0].rect, wasteRect))
    #expect(model.game.state.piles[waste].cards.last?.faceUp == true)
    #expect(model.game.state.piles[talon].cards.contains { $0.id == stockTop.id } == false)

    model.undo()
    #expect(model.stockDeal.isEmpty)
    #expect(model.stockDealIDs.isEmpty)
    #expect(model.game.state.piles[talon].cards.last?.id == stockTop.id)
    let undone = model.layout(in: model.tableArea).cards.filter { $0.cardID == stockTop.id }
    #expect(undone.count == 1)
    #expect(undone[0].pile == talon)

    model.redo()
    #expect(model.stockDealIDs.count == drawCount)
    let redoDeadline = Date().addingTimeInterval(4)
    while Date() < redoDeadline, !model.stockDealIDs.isEmpty {
        try await Task.sleep(for: .milliseconds(12))
    }
    #expect(model.stockDeal.isEmpty)
    #expect(model.stockDealIDs.isEmpty)
    let redone = model.layout(in: model.tableArea).cards.filter { $0.pile == waste }
    #expect(redone.count == 1)
    #expect(near(redone[0].rect, wasteRect))
}

@MainActor
private func hostTable(_ model: AppModel) -> NSWindow {
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 60, width: 1100, height: 760),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.appearance = NSAppearance(named: .aqua)
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: 1100, height: 760))
    window.orderFrontRegardless()
    return window
}

@MainActor
private func settleWindow(_ window: NSWindow) async throws {
    for _ in 0..<14 {
        window.layoutIfNeeded()
        window.displayIfNeeded()
        try await Task.sleep(for: .milliseconds(30))
    }
}

private struct MarkerSample {
    var name: String
    var frame: CGRect
}

@MainActor
private func cardMarkers(in window: NSWindow) -> [MarkerSample] {
    guard let content = window.contentView else { return [] }
    var found: [MarkerSample] = []
    func walk(_ view: NSView) {
        if let name = view.identifier?.rawValue, name.hasPrefix("card.") {
            found.append(MarkerSample(name: name, frame: view.convert(view.bounds, to: nil)))
        }
        for child in view.subviews { walk(child) }
    }
    walk(content)
    return found
}

@MainActor
private func cacheImage(_ window: NSWindow) -> CGImage? {
    guard let view = window.contentView else { return nil }
    guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return nil }
    view.cacheDisplay(in: view.bounds, to: rep)
    return rep.cgImage
}

@MainActor
private func windowListImage(_ window: NSWindow) -> CGImage? {
    typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
    guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else {
        return nil
    }
    let capture = unsafeBitCast(symbol, to: Capture.self)
    return capture(.null, 1 << 3, UInt32(window.windowNumber), 1 | 8)?.takeUnretainedValue()
}

private struct PaperSample {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
}

@MainActor
private func samplePaper(_ image: CGImage, window: NSWindow, marker: MarkerSample, dx: CGFloat, dy: CGFloat) -> PaperSample {
    let rep = NSBitmapImageRep(cgImage: image)
    let content = window.contentView
    let contentHeight = content?.bounds.height ?? window.frame.height
    let scaleX = CGFloat(image.width) / max(content?.bounds.width ?? window.frame.width, 1)
    let scaleY = CGFloat(image.height) / max(contentHeight, 1)
    // cacheDisplay images are the content view, origin top-left. Marker frames are window coordinates, origin bottom-left.
    let local = content?.convert(marker.frame, from: nil) ?? marker.frame
    let x = Int(((local.minX + dx) * scaleX).rounded())
    let y = Int(((contentHeight - local.maxY + dy) * scaleY).rounded())
    guard x >= 0, y >= 0, x < rep.pixelsWide, y < rep.pixelsHigh,
          let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else {
        return PaperSample(red: 0, green: 0, blue: 0)
    }
    return PaperSample(red: color.redComponent, green: color.greenComponent, blue: color.blueComponent)
}

private func near(_ rect: CGRect, _ other: CGRect) -> Bool {
    abs(rect.midX - other.midX) < 3 && abs(rect.midY - other.midY) < 3
}

private func plantedAceOverKing() throws -> PlayableGame {
    var game = TableauGame(variant: .klondike, dealNumber: 3)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    let columns = game.layout.tableau
    game.state.piles[columns[0]].cards = [
        Card(id: 10, suit: .clubs, rank: .king, faceUp: false),
        Card(id: 11, suit: .hearts, rank: .five, faceUp: true)
    ]
    game.state.piles[columns[1]].cards = [
        Card(id: 12, suit: .diamonds, rank: .king, faceUp: true),
        Card(id: 1, suit: .spades, rank: .ace, faceUp: true)
    ]
    // The ace flies across this red king, so a see-through card would pick up the red.
    game.state.piles[columns[3]].cards = [Card(id: 13, suit: .hearts, rank: .king, faceUp: true)]
    game.state.piles[game.layout.talon[0]].cards = [Card(id: 20, suit: .diamonds, rank: .nine, faceUp: false)]
    game.state.piles[game.layout.waste[0]].cards = [Card(id: 21, suit: .clubs, rank: .eight, faceUp: true)]
    game.state.won = false
    game.state.moveCount = 0
    return PlayableGame(game: game)
}

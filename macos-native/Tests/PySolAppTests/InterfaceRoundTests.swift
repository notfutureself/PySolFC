import AppKit
import SwiftUI
import Testing
import PySolEngine
@testable import PySolApp

@Test func heldCardsStayAboveFlightsAndKeepTheirOwnOrder() {
    #expect(CardStacking.order(z: 1, held: true, flying: false) > CardStacking.order(z: 9_000, held: false, flying: true))
    #expect(CardStacking.order(z: 4, held: true, flying: true) == CardStacking.held + 4)
    #expect(CardStacking.order(z: 2, held: true, flying: false) < CardStacking.order(z: 3, held: true, flying: false))
    #expect(CardStacking.order(z: 8, held: false, flying: true) > CardStacking.order(z: 80, held: false, flying: false))
    #expect(CardStacking.order(z: 2.5, held: false, flying: false) == 2.5)
    #expect(AppModel.standardStatusLifetime == 6)
}

@Test func openingLayoutsStayBelowTheFlightBand() throws {
    for meta in GameCatalog.allMetadata {
        let game = try #require(GameCatalog.make(id: meta.id, dealNumber: 1))
        let geometry = TableGeometry.build(game: game)
        for card in geometry.cards {
            #expect(card.z < CardStacking.flight, "\(meta.id) card \(card.cardID)")
        }
    }
}

@MainActor
@Test func aDragStaysAboveACardThatIsStillFlying() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let area = CGSize(width: 1100, height: 800)
    model.updateTableArea(area)
    model.raiseDuration = 0.05
    let position = layeredKlondike()
    model.installGame(position.game)
    model.showStatus("still here")

    let before = model.layout(in: area)
    for card in before.cards {
        #expect(model.stackOrder(for: card) == card.z)
    }
    let five = try #require(before.cards.first { $0.cardID == position.five })
    model.doubleClick(.card(five))
    #expect(model.statusNote == nil)
    let target = model.game.state.piles[position.target]
    #expect(target.cards.last?.id == position.five)

    let flown = model.layout(in: area)
    let fiveAfter = try #require(flown.cards.first { $0.cardID == position.five })
    let resting = try #require(flown.cards.first { $0.cardID == position.restingTop })
    let run = try runFrames(position, in: flown)
    #expect(fiveAfter.z > run[0].z)
    #expect(model.stackOrder(for: fiveAfter) == CardStacking.flight + fiveAfter.z)
    #expect(model.stackOrder(for: fiveAfter) > model.stackOrder(for: resting))

    model.updateDrag(frame: run[0], translation: CGSize(width: 36, height: 18))
    expectRunOnTop(model, run: run, among: flown.cards)
    #expect(model.stackOrder(for: fiveAfter) > model.stackOrder(for: resting))

    // The raise timer runs out while the hand is still down. The pinned flight stays above the table.
    model.sweepRaises(at: .distantFuture)
    expectRunOnTop(model, run: run, among: flown.cards)
    #expect(model.stackOrder(for: fiveAfter) >= CardStacking.flight)
    #expect(model.stackOrder(for: fiveAfter) > model.stackOrder(for: resting))

    model.endDrag(at: CGPoint(x: -1_000, y: -1_000), area: area)
    #expect(model.drag == nil)
    #expect(model.stackOrder(for: fiveAfter) == fiveAfter.z)
    #expect(model.stackOrder(for: resting) == resting.z)
}

@Test func scoreLabelsSpreadWhenTheToolbarHasRoom() {
    let wide = ScoreSpreadLayout.frames(
        widths: [48, 26, 37, 44],
        heights: [16, 16, 16, 16],
        in: CGRect(x: 0, y: 0, width: 600, height: 28)
    )
    #expect(wide.count == 4)
    for pair in zip(wide, wide.dropFirst()) {
        #expect(pair.1.minX - pair.0.maxX >= 28)
    }
    let tight = ScoreSpreadLayout.frames(
        widths: [80, 70, 90, 80],
        heights: [16, 16, 16, 16],
        in: CGRect(x: 0, y: 0, width: 340, height: 28)
    )
    for pair in zip(tight, tight.dropFirst()) {
        let gap = pair.1.minX - pair.0.maxX
        #expect(gap >= 0)
        #expect(gap < 28)
    }
}

@MainActor
@Test func tableMessagesLeaveOnTheirOwnAndWhenThePlayerActs() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    #expect(model.statusLifetime == AppModel.standardStatusLifetime)

    model.showHint()
    #expect(model.statusNote != nil)
    #expect(model.hintMove != nil)
    model.dismissStatus(generation: model.statusGeneration)
    #expect(model.statusNote == nil)
    #expect(model.hintMove == nil)

    model.showStatus("before deal")
    #expect(model.canDealStock)
    model.dealStock()
    #expect(model.statusNote == nil)

    model.showStatus("before new deal")
    model.newDeal()
    #expect(model.statusNote == nil)

    model.showStatus("before restart")
    model.restartDeal()
    #expect(model.statusNote == nil)

    model.showStatus("first")
    let first = model.statusGeneration
    model.showStatus("second")
    model.dismissStatus(generation: first)
    #expect(model.statusNote == "second")
    model.dismissStatus(generation: model.statusGeneration)
    #expect(model.statusNote == nil)

    model.installGame(kingOnlyKlondike())
    model.autoComplete()
    #expect(model.statusNote == model.text("status.nothingToFinish"))
    let shown = model.statusGeneration
    model.showStatus("kept")
    model.dismissStatus(generation: shown)
    #expect(model.statusNote == "kept")
    model.newDeal()
    #expect(model.statusNote == nil)
}

@MainActor
@Test func sidebarStatsAndSavedLanguage() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.setLanguage(.ptBR)
    let portuguese = try GameStore(directory: directory).loadProfile()
    #expect(portuguese.language == .ptBR)
    model.setLanguage(.en)
    #expect(try GameStore(directory: directory).loadProfile().language == .en)
    model.setLanguage(.system)
    #expect(try GameStore(directory: directory).loadProfile().language == .system)

    let cases: [(CGFloat, NavigationSplitViewVisibility, AppLanguage)] = [
        (1700, .all, .en),
        (1700, .detailOnly, .en),
        (1700, .all, .ptBR),
        (1700, .detailOnly, .ptBR),
        (1120, .all, .en),
        (1120, .all, .ptBR)
    ]
    for (width, sidebar, language) in cases {
        model.setLanguage(language)
        model.sidebarPage = .games
        let window = try await host(model, width: width, height: 860, sidebar: sidebar)
        var thrown: Error?
        do {
            let controls = probeControls(in: window)
            let report = "frame \(window.frame) toolbar \(toolbarDump(window))\n\(describe(controls))"
            try expectChrome(model, controls: controls, window: window, sidebarOpen: sidebar == .all, report: report)
            if sidebar == .all {
                try expectSidebar(model, controls: controls, window: window, report: report)
            }
        } catch {
            thrown = error
        }
        window.contentViewController = nil
        window.close()
        for _ in 0..<4 {
            await nextMainTurn()
        }
        if let thrown { throw thrown }
    }
}

@MainActor
@Test func sidebarActionsFollowWhetherTheControlCanBeUsed() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    model.sidebarPage = .current
    let window = try await host(model, width: 1440, height: 860, sidebar: .all)
    defer {
        window.contentViewController = nil
        window.close()
    }
    #expect(model.canUndo == false)
    #expect(model.canRedo == false)
    window.appearance = NSAppearance(named: .aqua)
    for _ in 0..<4 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    let report = toolbarDump(window) + "\n" + describe(probeControls(in: window))
    let hint = try #require(findButton(model.text("toolbar.hint"), in: window), Comment(rawValue: report))
    let undo = try #require(findButton(model.text("toolbar.undo"), in: window), Comment(rawValue: report))
    let redo = try #require(findButton(model.text("toolbar.redo"), in: window), Comment(rawValue: report))
    #expect(hint.isEnabled)
    #expect(undo.isEnabled == false)
    #expect(redo.isEnabled == false)
    let hintInk = try #require(buttonInk(hint), Comment(rawValue: report))
    let undoInk = try #require(buttonInk(undo), Comment(rawValue: report))
    #expect(hintInk < 0.35, Comment(rawValue: "hint ink \(hintInk)\n\(report)"))
    #expect(hintInk < undoInk, Comment(rawValue: "hint \(hintInk) undo \(undoInk)\n\(report)"))

    let previous = try #require(findButton(model.text("deal.previous"), in: window), Comment(rawValue: report))
    let next = try #require(findButton(model.text("deal.next"), in: window), Comment(rawValue: report))
    #expect(previous.isEnabled)
    #expect(next.isEnabled)
    let previousInk = try #require(buttonInk(previous), Comment(rawValue: report))
    #expect(previousInk < 0.35, Comment(rawValue: "previous ink \(previousInk)\n\(report)"))
    #expect(previous.identifier?.rawValue == "sidebar.dealPrevious")
    #expect(next.identifier?.rawValue == "sidebar.dealNext")

    model.dealField = "0"
    model.commitDealField()
    for _ in 0..<4 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    let atFloor = toolbarDump(window) + "\n" + describe(probeControls(in: window))
    let held = try #require(findButton(model.text("deal.previous"), in: window), Comment(rawValue: atFloor))
    let forward = try #require(findButton(model.text("deal.next"), in: window), Comment(rawValue: atFloor))
    #expect(held.isEnabled == false)
    #expect(forward.isEnabled)
    let heldInk = try #require(buttonInk(held), Comment(rawValue: atFloor))
    let forwardInk = try #require(buttonInk(forward), Comment(rawValue: atFloor))
    #expect(forwardInk < 0.35, Comment(rawValue: "next ink \(forwardInk)\n\(atFloor)"))
    #expect(forwardInk < heldInk, Comment(rawValue: "next \(forwardInk) previous \(heldInk)\n\(atFloor)"))
}

@MainActor
@Test func longGameNamesStayClearOfTheScore() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    if let long = GameCatalog.make(id: "klondike-draw3", dealNumber: 1) {
        model.installGame(long)
    }
    #expect(model.game.metadata.id == "klondike-draw3")
    let cases: [(CGFloat, NavigationSplitViewVisibility, AppLanguage, Bool)] = [
        (1440, .detailOnly, .en, true),
        (1440, .all, .ptBR, false),
        (1120, .all, .ptBR, false),
        (1120, .detailOnly, .en, false)
    ]
    for (width, sidebar, language, _) in cases {
        model.setLanguage(language)
        model.sidebarPage = .games
        let window = try await host(model, width: width, height: 860, sidebar: sidebar)
        var thrown: Error?
        do {
            let controls = probeControls(in: window)
            let report = "frame \(window.frame) toolbar \(toolbarDump(window))\n\(describe(controls))"
            try expectGameTitleClear(model, controls: controls, window: window, sidebarOpen: sidebar == .all, report: report)
        } catch {
            thrown = error
        }
        window.contentViewController = nil
        window.close()
        for _ in 0..<4 {
            await nextMainTurn()
        }
        if let thrown { throw thrown }
    }
}

@MainActor
private func expectRunOnTop(_ model: AppModel, run: [CardFrame], among cards: [CardFrame]) {
    let held = cards.filter { model.isDragged($0) }
    #expect(held.map(\.cardID).sorted() == run.map(\.cardID).sorted())
    let ordered = held.sorted { $0.index < $1.index }
    for pair in zip(ordered, ordered.dropFirst()) {
        #expect(model.stackOrder(for: pair.0) < model.stackOrder(for: pair.1))
    }
    for hand in held {
        for other in cards where !model.isDragged(other) {
            #expect(model.stackOrder(for: hand) > model.stackOrder(for: other))
        }
    }
}

@MainActor
private func expectChrome(
    _ model: AppModel,
    controls: [ProbeControl],
    window: NSWindow,
    sidebarOpen: Bool,
    report: String
) throws {
    try expectSidebarButton(model, window: window, report: report)
    ToolbarSeam.align(window: window)
    #expect(
        ToolbarSeam.tableBandIsClear(window: window) == sidebarOpen,
        Comment(rawValue: "sidebarOpen \(sidebarOpen)\n\(ToolbarSeam.titlebarDump(window: window))\n\(report)")
    )
    let stats = try statusStats(model, controls: controls, window: window, sidebarOpen: sidebarOpen, report: report)
    try expectGameTitleClear(model, stats: stats, controls: controls, window: window, sidebarOpen: sidebarOpen, report: report)
    if sidebarOpen {
        let languageLabels = [
            model.text("language.menu"),
            model.text("language.system"),
            model.text("language.english"),
            model.text("language.portuguese")
        ]
        let onScreen = controls.filter { onScreen($0, window: window) }
        #expect(onScreen.allSatisfy { languageLabels.contains($0.label) == false }, Comment(rawValue: report))
    } else {
        try expectFloatingBlock(model, controls: controls, window: window, report: report)
    }
}

/// The title bar holds the sidebar button, just to the right of the traffic lights, and none of the old game controls.
@MainActor
private func expectSidebarButton(_ model: AppModel, window: NSWindow, report: String) throws {
    let gameLabels = [
        model.text("toolbar.newDeal"),
        model.text("toolbar.restartDeal"),
        model.text("toolbar.undo"),
        model.text("toolbar.redo"),
        model.text("toolbar.hint"),
        model.text("toolbar.rules"),
        model.text("toolbar.cardset"),
        model.text("toolbar.table")
    ]
    let visibleItems = toolbarControls(window).filter { toolbarItemIsInTitlebar($0, window: window) }
    #expect(window.toolbar?.isVisible != true, Comment(rawValue: report))
    #expect(visibleItems.allSatisfy { gameLabels.contains($0.label) == false }, Comment(rawValue: report))
    #expect(visibleItems.contains { $0.identifier.contains("toggleSidebar") } == false, Comment(rawValue: report))
    let button = try #require(findIdentifiedButton(SidebarTitlebarButton.identifier, in: window), Comment(rawValue: report))
    let frame = button.convert(button.bounds, to: nil)
    guard let anchor = window.standardWindowButton(.zoomButton)
        ?? window.standardWindowButton(.miniaturizeButton)
        ?? window.standardWindowButton(.closeButton) else {
        Issue.record("no traffic lights\n\(report)")
        return
    }
    let anchorFrame = anchor.convert(anchor.bounds, to: nil)
    #expect(frame.minX + 1 >= anchorFrame.maxX, Comment(rawValue: "toggle \(frame) lights \(anchorFrame)\n\(report)"))
    #expect(frame.minX < anchorFrame.maxX + 40, Comment(rawValue: "toggle \(frame) lights \(anchorFrame)\n\(report)"))
    #expect(abs(frame.midY - anchorFrame.midY) < 18, Comment(rawValue: "toggle \(frame) lights \(anchorFrame)\n\(report)"))
    #expect(frame.width >= 24, Comment(rawValue: "toggle \(frame)\n\(report)"))
    #expect(frame.height >= 18, Comment(rawValue: "toggle \(frame)\n\(report)"))
    let ink = drawnGlyphSpan(button)
    #expect(ink.width >= 14, Comment(rawValue: "glyph \(ink) frame \(frame)\n\(report)"))
    #expect(ink.height >= 12, Comment(rawValue: "glyph \(ink) frame \(frame)\n\(report)"))
    #expect(button.toolTip == model.sidebarToggleTitle() || button.accessibilityLabel() == model.sidebarToggleTitle(), Comment(rawValue: report))
}

/// Dark pixels the sidebar button actually paints. The button cell used to keep a large image and draw a dot.
@MainActor
private func drawnGlyphSpan(_ button: NSButton) -> CGSize {
    let scale = button.window?.backingScaleFactor ?? 2
    let bounds = button.bounds
    guard bounds.width > 1, bounds.height > 1,
          let rep = button.bitmapImageRepForCachingDisplay(in: bounds) else { return .zero }
    button.cacheDisplay(in: bounds, to: rep)
    let pixelsWide = rep.pixelsWide
    let pixelsHigh = rep.pixelsHigh
    var minX = pixelsWide
    var minY = pixelsHigh
    var maxX = 0
    var maxY = 0
    var any = false
    for y in 0..<pixelsHigh {
        for x in 0..<pixelsWide {
            guard let color = rep.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { continue }
            let coverage = color.alphaComponent
            let luminance = color.redComponent + color.greenComponent + color.blueComponent
            guard coverage > 0.25, luminance < 1.6 else { continue }
            any = true
            minX = min(minX, x)
            maxX = max(maxX, x)
            minY = min(minY, y)
            maxY = max(maxY, y)
        }
    }
    guard any else { return .zero }
    return CGSize(width: CGFloat(maxX - minX + 1) / scale, height: CGFloat(maxY - minY + 1) / scale)
}

@MainActor
private func statusStats(
    _ model: AppModel,
    controls: [ProbeControl],
    window: NSWindow,
    sidebarOpen: Bool,
    report: String
) throws -> [ProbeControl] {
    let prefix = sidebarOpen ? "stat" : "float"
    let moves = try #require(marker("\(prefix).moves", fallback: model.movesLabel(model.game.state.moveCount), in: controls, window: window), Comment(rawValue: report))
    let time = try #require(marker("\(prefix).time", fallback: model.timeText, in: controls, window: window), Comment(rawValue: report))
    let pass = try #require(marker("\(prefix).pass", fallback: model.passLabel(model.game.state.round), in: controls, window: window), Comment(rawValue: report))
    let score = try #require(marker("\(prefix).score", fallback: model.scoreLabel(model.game.state.score), in: controls, window: window), Comment(rawValue: report))
    return [moves, time, pass, score]
}

/// The game name stays the full string and sits above the four stats, in the sidebar or in the floating block.
@MainActor
private func expectGameTitleClear(
    _ model: AppModel,
    stats: [ProbeControl]? = nil,
    controls: [ProbeControl],
    window: NSWindow,
    sidebarOpen: Bool,
    report: String
) throws {
    let titleName = model.gameTitle(model.game.metadata)
    let titleID = sidebarOpen ? "sidebar.gameTitle" : "float.gameTitle"
    let resolved = try stats ?? statusStats(model, controls: controls, window: window, sidebarOpen: sidebarOpen, report: report)
    let title = try #require(marker(titleID, fallback: titleName, in: controls, window: window), Comment(rawValue: report))
    #expect(title.label == titleName || title.label.isEmpty, Comment(rawValue: report))
    #expect(!title.label.contains("…"), Comment(rawValue: report))
    for stat in resolved {
        let overlap = title.frame.intersection(stat.frame)
        let clear = overlap.isNull || overlap.width < 1 || overlap.height < 1
        #expect(clear, Comment(rawValue: "title \(title.frame) stat \(stat.identifier) \(stat.frame)\n\(report)"))
        #expect(title.frame.midY + 1 >= stat.frame.midY, Comment(rawValue: "title y \(title.frame.midY) stat \(stat.identifier) y \(stat.frame.midY)\n\(report)"))
    }
}

/// While the sidebar is hidden, the stats sit in the empty corner the placement picks.
@MainActor
private func expectFloatingBlock(
    _ model: AppModel,
    controls: [ProbeControl],
    window: NSWindow,
    report: String
) throws {
    let block = try #require(marker("float.block", fallback: "", in: controls, window: window), Comment(rawValue: report))
    guard let content = window.contentView else { return }
    let bounds = content.convert(content.bounds, to: nil)
    let geometry = model.layout(in: model.tableArea)
    let origin = model.visibleTable.width > 40 ? model.visibleTable.origin : .zero
    let viewport = model.visibleTable.width > 40 ? model.visibleTable.size : model.tableArea
    let cards = geometry.cards.map { $0.rect.offsetBy(dx: -origin.x, dy: -origin.y) }
    let corner = FloatingStatsPlacement.corner(viewport: viewport, cardRects: cards)
    let expected = FloatingStatsPlacement.frame(corner, viewport: viewport)
    // The block is placed in the detail, whose top is the window content. Compare its corner.
    switch corner {
    case .bottomLeading:
        #expect(block.frame.minX < bounds.minX + expected.maxX + 40, Comment(rawValue: "block \(block.frame) expected \(expected)\n\(report)"))
        #expect(block.frame.maxY < bounds.minY + viewport.height * 0.55, Comment(rawValue: "block \(block.frame) viewport \(viewport)\n\(report)"))
    case .bottomTrailing:
        #expect(block.frame.maxX > bounds.maxX - 80, Comment(rawValue: report))
        #expect(block.frame.maxY < bounds.minY + viewport.height * 0.55, Comment(rawValue: report))
    case .topTrailing:
        #expect(block.frame.maxX > bounds.maxX - 80, Comment(rawValue: report))
        #expect(block.frame.minY > bounds.maxY - viewport.height * 0.45, Comment(rawValue: report))
    case .topLeading:
        #expect(block.frame.minX < bounds.minX + 80, Comment(rawValue: report))
        #expect(block.frame.minY > bounds.maxY - viewport.height * 0.45, Comment(rawValue: report))
    }
    let cardMarkers = controls.filter { $0.identifier.hasPrefix("card.") && onScreen($0, window: window) }
    for card in cardMarkers {
        let overlap = block.frame.intersection(card.frame)
        let clear = overlap.isNull || overlap.width < 2 || overlap.height < 2
        #expect(clear, Comment(rawValue: "block \(block.frame) covers \(card.identifier) \(card.frame)\n\(report)"))
    }
}

@MainActor
private func expectSidebar(_ model: AppModel, controls: [ProbeControl], window: NSWindow, report: String) throws {
    let surprise = try #require(marker("sidebar.surprise", fallback: model.text("toolbar.surprise"), in: controls, window: window), Comment(rawValue: report))
    let favorites = try #require(marker("sidebar.favorites", fallback: model.text("browser.favorites"), in: controls, window: window), Comment(rawValue: report))
    #expect(abs(surprise.frame.width - favorites.frame.width) < 3, Comment(rawValue: report))
    #expect(abs(surprise.frame.minX - favorites.frame.minX) < 3, Comment(rawValue: report))
    #expect(abs(surprise.frame.height - favorites.frame.height) < 6, Comment(rawValue: report))
    #expect(abs(surprise.frame.midX - favorites.frame.midX) < 3, Comment(rawValue: report))
    let title = try #require(marker("sidebar.gameTitle", fallback: model.gameTitle(model.game.metadata), in: controls, window: window), Comment(rawValue: report))
    let tabs = try #require(marker("sidebar.tabs", fallback: model.text("sidebar.games"), in: controls, window: window), Comment(rawValue: report))
    #expect(title.frame.midY > surprise.frame.midY, Comment(rawValue: "title \(title.frame) surprise \(surprise.frame)\n\(report)"))
    #expect(tabs.frame.midY > surprise.frame.midY, Comment(rawValue: "tabs \(tabs.frame) surprise \(surprise.frame)\n\(report)"))
}

@MainActor
private func host(_ model: AppModel, width: CGFloat, height: CGFloat, sidebar: NavigationSplitViewVisibility) async throws -> NSWindow {
    let window = NSWindow(
        contentRect: NSRect(x: 40, y: 80, width: width, height: height),
        styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
        backing: .buffered,
        defer: false
    )
    window.isReleasedWhenClosed = false
    window.ignoresMouseEvents = true
    window.alphaValue = 0
    window.appearance = NSAppearance(named: .aqua)
    model.columnVisibility = sidebar
    window.contentViewController = NSHostingController(rootView: GameSplitView(model: model))
    window.setContentSize(NSSize(width: width, height: height))
    window.orderFrontRegardless()
    // One main-queue turn lays the toolbar out. A nested RunLoop.run lets other tests re-enter AppKit.
    for _ in 0..<8 {
        window.layoutIfNeeded()
        await nextMainTurn()
    }
    return window
}

@MainActor
private func nextMainTurn() async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        DispatchQueue.main.async {
            continuation.resume()
        }
    }
}

private struct ProbeControl {
    var label: String
    var identifier: String
    var frame: NSRect
    var isButton: Bool
    var isField: Bool
}

@MainActor
private func probeControls(in window: NSWindow) -> [ProbeControl] {
    var found: [ProbeControl] = []
    var seen = Set<ObjectIdentifier>()
    func walk(_ view: NSView) {
        guard seen.insert(ObjectIdentifier(view)).inserted else { return }
        let frame = view.convert(view.bounds, to: nil)
        let label = controlLabel(view)
        let identifier = view.identifier?.rawValue ?? ""
        let marked = identifier.hasPrefix("stat.") || identifier.hasPrefix("sidebar.") || identifier.hasPrefix("float.") || identifier.hasPrefix("card.")
        if marked || (!label.isEmpty && frame.width > 1 && frame.height > 1) {
            found.append(ProbeControl(
                label: label,
                identifier: identifier,
                frame: frame,
                isButton: view is NSButton,
                isField: view is NSTextField
            ))
        }
        for subview in view.subviews {
            walk(subview)
        }
    }
    if let content = window.contentView {
        walk(content)
        var ancestor = content.superview
        while let view = ancestor {
            walk(view)
            ancestor = view.superview
        }
    }
    if let toolbar = window.toolbar {
        for item in toolbar.items {
            if let view = item.view {
                walk(view)
            }
        }
    }
    return found
}

@MainActor
private func controlLabel(_ view: NSView) -> String {
    if let button = view as? NSButton, !button.title.isEmpty {
        return button.title
    }
    if let field = view as? NSTextField, !(view is NSTextView), !field.stringValue.isEmpty {
        return field.stringValue
    }
    if let label = view.accessibilityLabel(), !label.isEmpty {
        return label
    }
    return ""
}

@MainActor
private func findIdentifiedButton(_ identifier: String, in window: NSWindow) -> NSButton? {
    var found: NSButton?
    func walk(_ view: NSView) {
        if let button = view as? NSButton, button.identifier?.rawValue == identifier {
            let frame = button.convert(button.bounds, to: nil)
            if frame.width > 8, frame.height > 8 {
                found = button
            }
        }
        for subview in view.subviews { walk(subview) }
    }
    if let content = window.contentView {
        walk(content)
        var ancestor = content.superview
        while let view = ancestor {
            walk(view)
            ancestor = view.superview
        }
    }
    return found
}

@MainActor
private func findButton(_ title: String, in window: NSWindow) -> NSButton? {
    var found: NSButton?
    func walk(_ view: NSView) {
        if let button = view as? NSButton, button.title == title || button.accessibilityLabel() == title {
            let frame = button.convert(button.bounds, to: nil)
            if frame.width > 8, frame.height > 8 {
                found = button
            }
        }
        for subview in view.subviews { walk(subview) }
    }
    if let content = window.contentView { walk(content) }
    return found
}

/// Brightness of the button's title ink. Lower is darker. Catalog colors resolve in the button's appearance.
@MainActor
private func buttonInk(_ button: NSButton) -> CGFloat? {
    let color = button.attributedTitle.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        ?? button.contentTintColor
    guard let color else { return nil }
    var resolved: NSColor?
    button.effectiveAppearance.performAsCurrentDrawingAppearance {
        resolved = color.usingColorSpace(.sRGB)
    }
    guard let rgb = resolved else { return nil }
    return (rgb.redComponent + rgb.greenComponent + rgb.blueComponent) / 3
}

/// A hidden toolbar can leave an item view with a frame. Only a control in the titlebar band counts.
@MainActor
private func toolbarItemIsInTitlebar(_ control: ProbeControl, window: NSWindow) -> Bool {
    guard window.toolbar?.isVisible == true else { return false }
    guard let content = window.contentView else { return false }
    let bounds = content.convert(content.bounds, to: nil)
    let titleBand = NSRect(x: bounds.minX, y: bounds.maxY - 80, width: bounds.width, height: 80)
    return control.frame.width > 8 && control.frame.height > 8 && titleBand.intersects(control.frame)
}

@MainActor
private func toolbarControls(_ window: NSWindow) -> [ProbeControl] {
    guard let toolbar = window.toolbar else { return [] }
    return toolbar.items.compactMap { item in
        guard !item.label.isEmpty, let view = item.view else { return nil }
        let frame = view.convert(view.bounds, to: nil)
        guard frame.width > 1, frame.height > 1 else { return nil }
        return ProbeControl(label: item.label, identifier: item.itemIdentifier.rawValue, frame: frame, isButton: true, isField: false)
    }
}

private func topmost(_ label: String, in controls: [ProbeControl]) -> ProbeControl? {
    controls.filter { $0.label == label }.max { $0.frame.midY < $1.frame.midY }
}

/// The scoreboard fields are AppKit labels. Prefer the identifier so a parent accessibility label cannot win.
@MainActor
private func marker(_ identifier: String, fallback label: String, in controls: [ProbeControl], window: NSWindow) -> ProbeControl? {
    let marked = controls.filter { $0.identifier == identifier && onScreen($0, window: window) }
    if let best = marked.max(by: { $0.frame.width < $1.frame.width }) {
        return best
    }
    return controls.filter { $0.label == label && onScreen($0, window: window) }.max { $0.frame.midY < $1.frame.midY }
}

@MainActor
private func onScreen(_ control: ProbeControl, window: NSWindow) -> Bool {
    guard let content = window.contentView else { return false }
    let bounds = content.convert(content.bounds, to: nil).insetBy(dx: -4, dy: -4)
    return control.frame.width > 8 && control.frame.height > 4 && bounds.intersects(control.frame)
}

private func button(_ label: String, in controls: [ProbeControl]) -> ProbeControl? {
    controls.filter { $0.isButton && $0.label == label }.max { $0.frame.width < $1.frame.width }
}

@MainActor
private func toolbarDump(_ window: NSWindow) -> String {
    guard let toolbar = window.toolbar else { return "none" }
    return toolbar.items.map { item in
        let frame = item.view.map { view in
            let rect = view.convert(view.bounds, to: nil)
            return "x=\(Int(rect.minX)) w=\(Int(rect.width)) y=\(Int(rect.midY))"
        } ?? "no-view"
        let superview = item.view?.superview.map { view in
            let rect = view.convert(view.bounds, to: nil)
            return " super=\(Int(rect.minX))+\(Int(rect.width))"
        } ?? ""
        return "\(item.itemIdentifier.rawValue) '\(item.label)' \(frame)\(superview)"
    }.joined(separator: " | ")
}

/// A clipping ancestor that does not contain the label's center would hide the spread text.
@MainActor
private func labelCenterIsVisible(_ identifier: String, in window: NSWindow) -> Bool {
    var visible = false
    func walk(_ view: NSView) {
        if view.identifier?.rawValue == identifier {
            let frame = view.convert(view.bounds, to: nil)
            let center = CGPoint(x: frame.midX, y: frame.midY)
            var ancestor = view.superview
            var covered = true
            while let host = ancestor {
                if host.clipsToBounds {
                    let hostFrame = host.convert(host.bounds, to: nil)
                    if !hostFrame.insetBy(dx: -1, dy: -1).contains(center) {
                        covered = false
                    }
                }
                ancestor = host.superview
            }
            visible = covered && frame.width > 1
        }
        for subview in view.subviews {
            walk(subview)
        }
    }
    if let content = window.contentView {
        walk(content)
        var ancestor = content.superview
        while let view = ancestor {
            walk(view)
            ancestor = view.superview
        }
    }
    return visible
}

private func describe(_ controls: [ProbeControl]) -> String {
    controls
        .sorted { lhs, rhs in
            if abs(lhs.frame.midY - rhs.frame.midY) > 8 { return lhs.frame.midY > rhs.frame.midY }
            return lhs.frame.minX < rhs.frame.minX
        }
        .map { "\($0.isButton ? "button" : "text") '\($0.label)' id=\($0.identifier) x=\(Int($0.frame.minX)) w=\(Int($0.frame.width)) h=\(Int($0.frame.height)) y=\(Int($0.frame.midY))" }
        .joined(separator: "\n")
}

@MainActor
private func makeModel() throws -> (AppModel, URL) {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-interface-\(UUID().uuidString)", isDirectory: true)
    return (AppModel(storeDirectory: directory), directory)
}

private struct LayeredDeal {
    var game: PlayableGame
    var five: Int
    var six: Int
    var nine: Int
    var eight: Int
    var seven: Int
    var restingTop: Int
    var target: Int
}

private func layeredKlondike() -> LayeredDeal {
    var game = TableauGame(variant: .klondike, dealNumber: 3)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    var nextID = 1
    func card(_ suit: Suit, _ rank: Rank) -> Card {
        let card = Card(id: nextID, suit: suit, rank: rank, faceUp: true)
        nextID += 1
        return card
    }
    func junk(_ count: Int) -> [Card] {
        (0..<count).map { _ in card(.clubs, .king) }
    }
    let columns = game.layout.tableau
    let restingTop = card(.diamonds, .king)
    game.state.piles[columns[0]].cards = junk(11) + [restingTop]
    let six = card(.spades, .six)
    game.state.piles[columns[1]].cards = junk(5) + [six]
    let five = card(.hearts, .five)
    game.state.piles[columns[2]].cards = [five]
    game.state.piles[columns[3]].cards = [card(.hearts, .king)]
    let nine = card(.hearts, .nine)
    let eight = card(.spades, .eight)
    let seven = card(.diamonds, .seven)
    game.state.piles[columns[4]].cards = [nine, eight, seven]
    return LayeredDeal(
        game: PlayableGame(game: game),
        five: five.id,
        six: six.id,
        nine: nine.id,
        eight: eight.id,
        seven: seven.id,
        restingTop: restingTop.id,
        target: columns[1]
    )
}

private func runFrames(_ position: LayeredDeal, in geometry: TableGeometry) throws -> [CardFrame] {
    try [position.nine, position.eight, position.seven].map { id in
        try #require(geometry.cards.first { $0.cardID == id })
    }
}

private func kingOnlyKlondike() -> PlayableGame {
    var game = TableauGame(variant: .klondike, dealNumber: 2)
    for index in game.state.piles.indices {
        game.state.piles[index].cards = []
    }
    game.state.piles[game.layout.tableau[0]].cards = [Card(id: 1, suit: .spades, rank: .king, faceUp: true)]
    game.state.piles[game.layout.talon[0]].cards = [Card(id: 2, suit: .clubs, rank: .queen, faceUp: false)]
    return PlayableGame(game: game)
}

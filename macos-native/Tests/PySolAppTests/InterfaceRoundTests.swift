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
@Test func toolbarSidebarAndSavedLanguage() async throws {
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

    let cases: [(CGFloat, NavigationSplitViewVisibility, AppLanguage, Bool)] = [
        (1700, .all, .en, true),
        (1700, .detailOnly, .en, true),
        (1700, .all, .ptBR, true),
        (1700, .detailOnly, .ptBR, true),
        (1120, .all, .en, false),
        (1120, .all, .ptBR, false)
    ]
    for (width, sidebar, language, wide) in cases {
        model.setLanguage(language)
        let window = try await host(model, width: width, height: 860, sidebar: sidebar)
        var thrown: Error?
        do {
            let controls = probeControls(in: window)
            let report = "frame \(window.frame) toolbar \(toolbarDump(window))\n\(describe(controls))"
            try expectToolbar(model, controls: controls, window: window, wide: wide, sidebarOpen: sidebar == .all, report: report)
            if sidebar == .all {
                try expectSidebar(model, controls: controls, report: report)
            }
        } catch {
            thrown = error
        }
        window.contentViewController = nil
        window.close()
        // Let the toolbar and the sidebar list finish releasing before the next case.
        for _ in 0..<4 {
            await nextMainTurn()
        }
        if let thrown { throw thrown }
    }
}

@MainActor
@Test func toolbarSymbolFollowsWhetherTheControlCanBeUsed() async throws {
    await AppKitTurnstile.enter()
    defer { AppKitTurnstile.leave() }
    let (model, directory) = try makeModel()
    defer { try? FileManager.default.removeItem(at: directory) }
    let window = try await host(model, width: 1440, height: 860, sidebar: .detailOnly)
    defer {
        window.contentViewController = nil
        window.close()
    }
    #expect(model.canUndo == false)
    #expect(model.canRedo == false)
    let hint = try #require(toolbarSymbol(model.text("toolbar.hint"), in: window), Comment(rawValue: toolbarDump(window)))
    let undo = try #require(toolbarSymbol(model.text("toolbar.undo"), in: window))
    let redo = try #require(toolbarSymbol(model.text("toolbar.redo"), in: window))
    #expect(hint.enabled)
    #expect(hint.name == "lightbulb")
    #expect(undo.enabled == false)
    #expect(undo.name == "arrow.uturn.backward")
    #expect(redo.enabled == false)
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
    for (width, sidebar, language, wide) in cases {
        model.setLanguage(language)
        let window = try await host(model, width: width, height: 860, sidebar: sidebar)
        var thrown: Error?
        do {
            let controls = probeControls(in: window)
            let report = "frame \(window.frame) toolbar \(toolbarDump(window))\n\(describe(controls))"
            try expectToolbar(model, controls: controls, window: window, wide: wide, sidebarOpen: sidebar == .all, report: report)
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
private func expectToolbar(
    _ model: AppModel,
    controls: [ProbeControl],
    window: NSWindow,
    wide: Bool,
    sidebarOpen: Bool,
    report: String
) throws {
    let moves = try #require(marker("stat.moves", fallback: model.movesLabel(model.game.state.moveCount), in: controls), Comment(rawValue: report))
    let time = try #require(marker("stat.time", fallback: model.timeText, in: controls), Comment(rawValue: report))
    let score = try #require(marker("stat.score", fallback: model.scoreLabel(model.game.state.score), in: controls), Comment(rawValue: report))
    let items = toolbarControls(window)
    let undo = try #require(items.first { $0.label == model.text("toolbar.undo") }, Comment(rawValue: report))
    var stats = [moves, time]
    if model.game.state.maxRounds != 1 {
        let pass = try #require(marker("stat.pass", fallback: model.passLabel(model.game.state.round), in: controls), Comment(rawValue: report))
        stats.append(pass)
    }
    stats.append(score)
    for pair in zip(stats, stats.dropFirst()) {
        let gap = pair.1.frame.minX - pair.0.frame.maxX
        #expect(gap >= (wide ? 28 : 4), Comment(rawValue: "gap \(gap)\n\(report)"))
    }
    let beforeActions = undo.frame.minX - score.frame.maxX
    #expect(beforeActions >= (wide ? 20 : 4), Comment(rawValue: "before actions \(beforeActions)\n\(report)"))
    #expect(abs(moves.frame.midY - undo.frame.midY) < 24, Comment(rawValue: "moves y \(moves.frame.midY) undo y \(undo.frame.midY)\n\(report)"))
    #expect(labelCenterIsVisible("stat.moves", in: window), Comment(rawValue: report))
    try expectGameTitleClear(model, stats: stats, controls: controls, report: report)
    let rightEdge = window.contentView?.convert(window.contentView?.bounds ?? .zero, to: nil).maxX ?? window.frame.width
    let toolbarY = undo.frame.midY
    let overflow = controls.filter { $0.label == "more toolbar items" }
    let rightmost = (items + overflow)
        .filter { abs($0.frame.midY - toolbarY) < 24 }
        .max { $0.frame.maxX < $1.frame.maxX }
    let edge = try #require(rightmost, Comment(rawValue: report))
    #expect(edge.frame.maxX >= rightEdge - (wide ? 36 : 48), Comment(rawValue: "right \(edge.frame.maxX) edge \(rightEdge) sidebar \(sidebarOpen)\n\(report)"))
    if let item = window.toolbar?.items.first(where: { $0.itemIdentifier.rawValue.contains("scoreboard") }),
       let view = item.view, let superview = view.superview {
        let itemRect = view.convert(view.bounds, to: nil)
        let superRect = superview.convert(superview.bounds, to: nil)
        #expect(superRect.insetBy(dx: -4, dy: -4).contains(itemRect), Comment(rawValue: "scoreboard \(itemRect) inside \(superRect)\n\(report)"))
    }
    let languageLabels = [
        model.text("language.menu"),
        model.text("language.system"),
        model.text("language.english"),
        model.text("language.portuguese")
    ]
    #expect(controls.allSatisfy { languageLabels.contains($0.label) == false }, Comment(rawValue: report))
}

/// The game name is a text field in the leading group. It stays the full string, and the score
/// labels start after it. A second field with the same name (the old centered title) fails this too.
@MainActor
private func expectGameTitleClear(
    _ model: AppModel,
    stats: [ProbeControl],
    controls: [ProbeControl],
    report: String
) throws {
    let titleName = model.gameTitle(model.game.metadata)
    let titles = controls.filter { control in
        control.isField && (control.identifier == "toolbar.gameTitle" || control.label == titleName)
    }
    let title = try #require(titles.first { $0.identifier == "toolbar.gameTitle" }, Comment(rawValue: report))
    #expect(titles.count == 1, Comment(rawValue: "titles \(titles.map { "\($0.identifier) \($0.frame)" })\n\(report)"))
    #expect(title.label == titleName, Comment(rawValue: report))
    #expect(!title.label.contains("…"), Comment(rawValue: report))
    let font = NSFont.preferredFont(forTextStyle: .headline)
    let textWidth = (titleName as NSString).size(withAttributes: [.font: font]).width
    #expect(title.frame.width + 1 >= textWidth * 0.9, Comment(rawValue: "title \(title.frame.width) text \(textWidth)\n\(report)"))
    for field in titles {
        #expect(field.frame.width + 1 >= textWidth * 0.9, Comment(rawValue: "field \(field.identifier) \(field.frame.width) text \(textWidth)\n\(report)"))
        for stat in stats {
            let overlap = field.frame.intersection(stat.frame)
            let clear = overlap.isNull || overlap.width < 1 || overlap.height < 1
            #expect(clear, Comment(rawValue: "title \(field.frame) stat \(stat.identifier) \(stat.frame)\n\(report)"))
        }
    }
    if let moves = stats.first {
        #expect(moves.frame.minX + 1 >= title.frame.maxX, Comment(rawValue: "moves \(moves.frame.minX) title \(title.frame.maxX)\n\(report)"))
    }
}

@MainActor
private func expectSidebar(_ model: AppModel, controls: [ProbeControl], report: String) throws {
    let surprise = try #require(marker("sidebar.surprise", fallback: model.text("toolbar.surprise"), in: controls), Comment(rawValue: report))
    let favorites = try #require(marker("sidebar.favorites", fallback: model.text("browser.favorites"), in: controls), Comment(rawValue: report))
    #expect(abs(surprise.frame.width - favorites.frame.width) < 3, Comment(rawValue: report))
    #expect(abs(surprise.frame.minX - favorites.frame.minX) < 3, Comment(rawValue: report))
    #expect(abs(surprise.frame.height - favorites.frame.height) < 6, Comment(rawValue: report))
    #expect(abs(surprise.frame.midX - favorites.frame.midX) < 3, Comment(rawValue: report))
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
    window.contentViewController = NSHostingController(rootView: InterfaceHost(model: model, sidebar: sidebar))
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

private struct InterfaceHost: View {
    @Bindable var model: AppModel
    var sidebar: NavigationSplitViewVisibility

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(sidebar)) {
            GameBrowser(model: model)
                .navigationSplitViewColumnWidth(min: 220, ideal: 250, max: 320)
        } detail: {
            TableScreen(model: model)
        }
        .navigationSplitViewStyle(.balanced)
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
        let marked = identifier.hasPrefix("stat.") || identifier.hasPrefix("sidebar.")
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
private func toolbarSymbol(_ label: String, in window: NSWindow) -> ToolbarSymbolView? {
    guard let item = window.toolbar?.items.first(where: { $0.label == label }), let root = item.view else { return nil }
    return firstSymbol(in: root)
}

@MainActor
private func firstSymbol(in view: NSView) -> ToolbarSymbolView? {
    if let symbol = view as? ToolbarSymbolView { return symbol }
    for subview in view.subviews {
        if let symbol = firstSymbol(in: subview) { return symbol }
    }
    return nil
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
private func marker(_ identifier: String, fallback label: String, in controls: [ProbeControl]) -> ProbeControl? {
    if let marked = controls.filter({ $0.identifier == identifier }).max(by: { $0.frame.width < $1.frame.width }) {
        return marked
    }
    return topmost(label, in: controls)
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

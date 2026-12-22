import AppKit
import QuartzCore
import SwiftUI
import PySolEngine

struct TableScreen: View {
    @Bindable var model: AppModel

    var body: some View {
        ZStack {
            // The title bar is transparent, so the felt continues under the traffic lights
            // and the sidebar button. There is no separate title-bar fill over the table.
            MetalFeltBackground(theme: model.theme, tile: model.tileImage(), scale: model.activeTile?.scale ?? .tile, bridge: model.metalBridge)
                .ignoresSafeArea(edges: .top)
            // The same translucent material as the sidebar, across the top of the table under the
            // native toolbar title and subtitle, so both stay legible over the dark felt.
            GeometryReader { proxy in
                let top = proxy.safeAreaInsets.top
                Rectangle()
                    .fill(.regularMaterial)
                    .frame(height: top)
                    .offset(y: -top)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            GeometryReader { proxy in
                let proposed = proxy.size
                let width = model.tableWidth(proposed: proposed.width)
                let area = CGSize(width: width, height: proposed.height)
                ScrollView([.horizontal, .vertical]) {
                    // Identity follows the ruleset so a switch never diffs the previous game's slots.
                    TableCanvas(model: model, area: area, metalBridge: model.metalBridge, topSafeAreaInset: proxy.safeAreaInsets.top)
                        .id(model.game.metadata.id)
                }
                .scrollContentBackground(.hidden)
                .frame(width: proposed.width, height: proposed.height, alignment: .topLeading)
                .onChange(of: area, initial: true) { _, newValue in
                    model.updateTableArea(newValue)
                }
                .onChange(of: proposed.width) { _, newValue in
                    model.noteProposedWidth(newValue)
                }
                .background {
                    ColumnSpanProbe(
                        onChange: { model.noteColumnSpan($0) },
                        onWindow: { model.noteGameWindow($0) },
                        onSidebarHidden: { model.noteSidebarHidden($0) }
                    )
                }
            }
            Group {
                if let note = model.statusNote {
                    TableStatusMessage(text: note)
                        .padding(28)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: TableStatusChrome.alignment)
                        .transition(.opacity)
                }
            }
            .animation(TableMotion.fade, value: model.statusNote)
            .allowsHitTesting(false)
            Group {
                if model.game.state.won {
                    WinOverlay(model: model)
                        .transition(.opacity)
                }
            }
            .animation(TableMotion.fade, value: model.game.state.won)
        }
        .popover(isPresented: $model.showRules, arrowEdge: .bottom) {
            RulesPopover(model: model, meta: model.rulesMetadata)
        }
    }
}

/// Reads the detail column of the enclosing split view. While the sidebar opens, that
/// column keeps its old width and moves right; the width still inside the window is what
/// the cards need.
private struct ColumnSpanProbe: NSViewRepresentable {
    var onChange: (TableColumnSpan) -> Void
    var onWindow: (NSWindow?) -> Void
    var onSidebarHidden: (Bool) -> Void = { _ in }

    func makeNSView(context: Context) -> ColumnSpanView {
        let view = ColumnSpanView()
        view.onChange = onChange
        view.onWindow = onWindow
        view.onSidebarHidden = onSidebarHidden
        return view
    }

    func updateNSView(_ nsView: ColumnSpanView, context: Context) {
        nsView.onChange = onChange
        nsView.onWindow = onWindow
        nsView.onSidebarHidden = onSidebarHidden
        nsView.onWindow(nsView.window)
        if let hidden = TableColumnSpan.sidebarIsHidden(from: nsView) {
            nsView.onSidebarHidden(hidden)
        }
    }
}

final class ColumnSpanView: NSView {
    var onChange: (TableColumnSpan) -> Void = { _ in }
    var onWindow: (NSWindow?) -> Void = { _ in }
    var onSidebarHidden: (Bool) -> Void = { _ in }
    private var displayLink: CADisplayLink?
    private var last: TableColumnSpan?
    private var pending: TableColumnSpan?
    private var deliverQueued = false

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            stopDisplayLink()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        onWindow(window)
        stopDisplayLink()
        guard let window else { return }
        // CADisplayLink's own factory is unavailable on macOS. The window's link follows that display's refresh.
        let link = window.displayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        sample()
    }

    @objc private func tick(_ link: CADisplayLink) {
        _ = link
        sample()
    }

    /// The sidebar moves on the display refresh. A fixed timer falls between those frames, so the
    /// cards step. Sampling from `layout` re-enters the sidebar list, so the link measures the
    /// column and the next turn applies the newest width. One turn is a single frame, in step with the slide.
    private func sample() {
        if let window {
            FullscreenSidebarTitlebar.sync(window: window)
        }
        if let hidden = TableColumnSpan.sidebarIsHidden(from: self) {
            onSidebarHidden(hidden)
        }
        guard let span = TableColumnSpan.measure(from: self) else { return }
        if let last, last.nearlyEquals(span) { return }
        last = span
        pending = span
        guard !deliverQueued else { return }
        deliverQueued = true
        DispatchQueue.main.async { [weak self] in
            self?.deliver()
        }
    }

    private func deliver() {
        deliverQueued = false
        guard let pending else { return }
        self.pending = nil
        onChange(pending)
    }

    private func stopDisplayLink() {
        displayLink?.invalidate()
        displayLink = nil
    }
}

extension TableColumnSpan {
    /// The detail column that contains `view`, and how much of it still meets the window.
    @MainActor
    static func measure(from view: NSView) -> TableColumnSpan? {
        var current: NSView? = view
        while let view = current {
            if let split = view.superview as? NSSplitView {
                guard let content = split.window?.contentView else { return nil }
                // The split view grows past the window while the sidebar opens, so its own
                // frame is not the clip. The on-screen width is what still meets the window.
                let column = split.convert(view.frame, to: nil)
                let windowRect = content.convert(content.bounds, to: nil)
                let visible = column.intersection(windowRect).width
                guard visible > 40, view.frame.width > 40 else { return nil }
                return TableColumnSpan(visibleWidth: visible, columnWidth: view.frame.width)
            }
            current = view.superview
        }
        return nil
    }

    /// True when the split view has no open sidebar column. A collapsed or missing first
    /// column counts as hidden, even if the SwiftUI binding still says the sidebar is shown.
    @MainActor
    static func sidebarIsHidden(from view: NSView) -> Bool? {
        if let window = view.window {
            return sidebarIsHidden(in: window)
        }
        return sidebarIsHidden(walkingFrom: view)
    }

    @MainActor
    static func sidebarIsHidden(in window: NSWindow) -> Bool? {
        guard let root = window.contentView?.superview ?? window.contentView else { return nil }
        return sidebarIsHidden(searching: root)
    }

    @MainActor
    private static func sidebarIsHidden(walkingFrom view: NSView) -> Bool? {
        var current: NSView? = view
        while let node = current {
            if let split = node.superview as? NSSplitView, split.isVertical {
                return hiddenSidebar(in: split)
            }
            current = node.superview
        }
        return nil
    }

    @MainActor
    private static func sidebarIsHidden(searching root: NSView) -> Bool? {
        if let split = root as? NSSplitView, split.isVertical {
            return hiddenSidebar(in: split)
        }
        for child in root.subviews {
            if let hidden = sidebarIsHidden(searching: child) {
                return hidden
            }
        }
        return nil
    }

    @MainActor
    private static func hiddenSidebar(in split: NSSplitView) -> Bool {
        let columns = split.arrangedSubviews
        guard columns.count >= 2 else { return true }
        let sidebar = columns[0]
        return sidebar.isHidden || sidebar.frame.width < 40
    }
}

/// Even gaps, including the ends, so moves, time, and score stay apart when the toolbar has room.
/// Obstacles, such as the game name, split that space. Labels stay in the pieces that remain.
enum ScoreSpreadLayout {
    static func frames(widths: [CGFloat], heights: [CGFloat], in bounds: CGRect, avoiding obstacles: [CGRect] = []) -> [CGRect] {
        guard !widths.isEmpty, widths.count == heights.count, bounds.width > 1 else { return [] }
        let segments = freeSegments(in: bounds, avoiding: obstacles, padding: 10)
        if segments.count == 1 {
            return spread(widths: widths, heights: heights, in: segments[0])
        }
        if segments.isEmpty {
            return spread(widths: widths, heights: heights, in: bounds)
        }
        return spread(widths: widths, heights: heights, across: segments, bounds: bounds)
    }

    /// Horizontal slices of `bounds` that do not meet an obstacle. Padding keeps text off the obstacle.
    static func freeSegments(in bounds: CGRect, avoiding obstacles: [CGRect], padding: CGFloat) -> [CGRect] {
        var blocked: [(CGFloat, CGFloat)] = []
        for obstacle in obstacles {
            guard obstacle.width > 1, obstacle.height > 1 else { continue }
            guard obstacle.maxY >= bounds.minY - 8, obstacle.minY <= bounds.maxY + 8 else { continue }
            let start = max(bounds.minX, obstacle.minX - padding)
            let end = min(bounds.maxX, obstacle.maxX + padding)
            guard end - start > 1 else { continue }
            blocked.append((start, end))
        }
        blocked.sort { $0.0 < $1.0 }
        var merged: [(CGFloat, CGFloat)] = []
        for span in blocked {
            if let last = merged.last, span.0 <= last.1 + 1 {
                merged[merged.count - 1].1 = max(last.1, span.1)
            } else {
                merged.append(span)
            }
        }
        var segments: [CGRect] = []
        var cursor = bounds.minX
        for (start, end) in merged {
            if start - cursor > 8 {
                segments.append(CGRect(x: cursor, y: bounds.minY, width: start - cursor, height: bounds.height))
            }
            cursor = max(cursor, end)
        }
        if bounds.maxX - cursor > 8 {
            segments.append(CGRect(x: cursor, y: bounds.minY, width: bounds.maxX - cursor, height: bounds.height))
        }
        return segments
    }

    private static func spread(widths: [CGFloat], heights: [CGFloat], in bounds: CGRect) -> [CGRect] {
        let text = widths.reduce(0, +)
        let gap = max(0, (bounds.width - text) / CGFloat(widths.count + 1))
        var x = bounds.minX + gap
        return zip(widths, heights).map { width, height in
            let y = bounds.minY + (bounds.height - height) / 2
            let rect = CGRect(x: x, y: y, width: width, height: height)
            x += width + gap
            return rect
        }
    }

    /// Places labels in order across more than one free slice, skipping the blocked part.
    private static func spread(widths: [CGFloat], heights: [CGFloat], across segments: [CGRect], bounds: CGRect) -> [CGRect] {
        let text = widths.reduce(0, +)
        let free = segments.reduce(CGFloat(0)) { $0 + $1.width }
        let gap = max(0, (free - text) / CGFloat(widths.count + 1))
        var segmentIndex = 0
        var x = segments[0].minX + min(gap, max(0, segments[0].width - (widths.first ?? 0)))
        return zip(widths, heights).map { width, height in
            while segmentIndex < segments.count, x + width > segments[segmentIndex].maxX + 0.5 {
                segmentIndex += 1
                if segmentIndex < segments.count {
                    x = segments[segmentIndex].minX + min(gap, 12)
                }
            }
            let host = segmentIndex < segments.count ? segments[segmentIndex] : segments[segments.count - 1]
            let y = bounds.minY + (bounds.height - height) / 2
            let rect = CGRect(x: min(x, host.maxX - width), y: y, width: width, height: height)
            x = rect.maxX + gap
            return rect
        }
    }
}

/// Drop-target, selection, and hint rings. The drop target stays off gold, light blue, and white.
enum TableHighlight {
    static let selection = (red: 0.98, green: 0.82, blue: 0.28)
    static let hint = (red: 0.55, green: 0.88, blue: 1.0)
    static let destination = (red: 0.95, green: 0.36, blue: 0.05)

    static var selectionColor: Color { color(selection) }
    static var hintColor: Color { color(hint) }
    static var destinationColor: Color { color(destination) }

    private static func color(_ rgb: (red: Double, green: Double, blue: Double)) -> Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }
}

/// Light card behind the win title. Opaque so green felt and picture tables do not show through.
enum WinCardChrome {
    static let fill = (red: 0.985, green: 0.975, blue: 0.955)
    static let title = (red: 0.11, green: 0.12, blue: 0.14)
    static let detail = (red: 0.24, green: 0.26, blue: 0.30)

    static var fillColor: Color { Color(red: fill.red, green: fill.green, blue: fill.blue) }
    static var titleColor: Color { Color(red: title.red, green: title.green, blue: title.blue) }
    static var detailColor: Color { Color(red: detail.red, green: detail.green, blue: detail.blue) }
}


struct TableCanvas: View {
    var model: AppModel
    var area: CGSize
    var metalBridge: MetalTableBridge
    var topSafeAreaInset: CGFloat

    var body: some View {
        // One snapshot: slot indices and the pile array come from the same game value.
        let game = model.game
        let piles = game.state.piles
        let usable = resolvedArea
        let geometry = model.layout(in: usable)
        let metrics = geometry.metrics
        let held = model.heldCardIDs
        let absent = model.absentCardIDs
        let home = DragReveal.homeFrames(cards: geometry.cards, piles: piles, held: absent)
        let dealingIDs = model.stockDealIDs
        let lingering = model.lingeringFrames().filter { frame in
            !geometry.cards.contains { $0.cardID == frame.cardID }
                && !model.gatheringCardIDs.contains(frame.cardID)
                && !dealingIDs.contains(frame.cardID)
        }
        let lingeringIDs = Set(lingering.map(\.cardID))
        let revealed = home.filter { frame in
            !geometry.cards.contains { $0.cardID == frame.cardID }
                && !lingeringIDs.contains(frame.cardID)
        }
        let revealedIDs = Set(revealed.map(\.cardID))
        let gathering = model.suitGather
        let dealing = model.stockDeal
        let board = CGSize(
            width: max(geometry.size.width, usable.width),
            height: max(geometry.size.height, usable.height)
        )
        let useMetal = MetalTableSupport.isAvailable
        if useMetal {
            let scene = buildMetalScene(
                geometry: geometry,
                piles: piles,
                held: held,
                absent: absent,
                home: home,
                revealed: revealed,
                lingering: lingering,
                gathering: gathering,
                dealing: dealing,
                dealingIDs: dealingIDs,
                metrics: metrics
            )
            let atlasSource = MetalTableBridge.AtlasSource(
                cardsetID: model.profile.cardsetID,
                cardset: model.activeCardset,
                classicDeckURL: model.classicDeckURL,
                art: model.art,
                theme: model.theme
            )
            metalBridge.update(scene: scene, atlasSource: atlasSource, topSafeAreaInset: topSafeAreaInset)
        }
        return ZStack(alignment: .topLeading) {
            Color.white.opacity(0.001)
                .frame(width: board.width, height: board.height)
            ForEach(geometry.slots) { slot in
                if piles.indices.contains(slot.pile), DragReveal.showsEmptyOutline(piles[slot.pile], held: absent) {
                    if useMetal {
                        metalSlotSymbolView(slot, metrics: metrics)
                    } else {
                        slotView(slot, metrics: metrics)
                    }
                }
            }
            if useMetal {
                ForEach(lingering) { frame in
                    if let card = coveredCard(frame) {
                        metalCardMarker(card, frame: frame, metrics: metrics, role: .linger)
                    }
                }
                if let cover = model.stockDealCover,
                   !geometry.cards.contains(where: { $0.cardID == cover.cardID }),
                   !revealedIDs.contains(cover.cardID),
                   !lingering.contains(where: { $0.cardID == cover.cardID }),
                   !dealingIDs.contains(cover.cardID),
                   let card = coveredCard(cover) {
                    metalCardMarker(card, frame: cover, metrics: metrics, role: .linger)
                }
                ForEach(geometry.cards) { frame in
                    if !model.gatheringCardIDs.contains(frame.cardID),
                       !dealingIDs.contains(frame.cardID),
                       !held.contains(frame.cardID),
                       let card = model.card(at: frame) {
                        metalCardMarker(card, frame: frame, metrics: metrics, role: .resting)
                    }
                }
                ForEach(dealing) { item in
                    Color.clear
                        .frame(width: metrics.width, height: metrics.height)
                        .background { FrameMarker(name: "card.deal.\(item.cardID)") }
                        .position(x: item.rect.midX, y: item.rect.midY)
                        .allowsHitTesting(false)
                }
                ForEach(revealed) { frame in
                    if let card = model.card(at: frame) {
                        metalCardMarker(card, frame: frame, metrics: metrics, role: .resting)
                    }
                }
            } else {
                ForEach(lingering) { frame in
                    if let card = coveredCard(frame) {
                        placedCard(card, frame: frame, home: home, metrics: metrics, role: .linger)
                    }
                }
                if let cover = model.stockDealCover,
                   !geometry.cards.contains(where: { $0.cardID == cover.cardID }),
                   !revealedIDs.contains(cover.cardID),
                   !lingering.contains(where: { $0.cardID == cover.cardID }),
                   !dealingIDs.contains(cover.cardID),
                   let card = coveredCard(cover) {
                    placedCard(card, frame: cover, home: home, metrics: metrics, role: .linger)
                }
                ForEach(geometry.cards) { frame in
                    if !model.gatheringCardIDs.contains(frame.cardID),
                       !dealingIDs.contains(frame.cardID),
                       let card = model.card(at: frame) {
                        // While a card is held, this copy stays clear so the card under it shows.
                        placedCard(card, frame: frame, home: home, metrics: metrics, role: held.contains(frame.cardID) ? .keeper : .resting)
                    }
                }
                ForEach(gathering) { frame in
                    if let card = model.card(id: frame.cardID) {
                        placedCard(card, frame: frame, home: gathering, metrics: metrics, role: .gather)
                    }
                }
                ForEach(dealing) { item in
                    stockDealCard(item, metrics: metrics)
                }
                ForEach(revealed) { frame in
                    if let card = model.card(at: frame) {
                        placedCard(card, frame: frame, home: home, metrics: metrics, role: .resting)
                    }
                }
                ForEach(geometry.cards) { frame in
                    if held.contains(frame.cardID), let card = model.card(at: frame) {
                        placedCard(card, frame: frame, home: home, metrics: metrics, role: .hand)
                    }
                }
            }
            ForEach(geometry.slots) { slot in
                if let badge = model.badge(for: slot) {
                    Text(badge)
                        .font(.system(size: max(9, 11 * metrics.scale), weight: .semibold))
                        .foregroundStyle(useMetal ? Color.clear : Color.white)
                        .padding(.horizontal, 5 * metrics.scale)
                        .padding(.vertical, 1 * metrics.scale)
                        .background(useMetal ? Color.clear : Color.black.opacity(0.5), in: Capsule())
                        .position(x: slot.rect.midX, y: slot.rect.maxY + 8 * metrics.scale)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(width: board.width, height: board.height, alignment: .topLeading)
        .background { TableCanvasAnchorBox(model: model, metalBridge: metalBridge) }
        // The sidebar already eases. Animating the fitted size again would leave the cards behind it.
        .animation(nil, value: metrics.scale)
    }

    static func buildMetalScene(model: AppModel, area: CGSize) -> MetalTableScene {
        let canvas = TableCanvas(
            model: model,
            area: area,
            metalBridge: MetalTableBridge(),
            topSafeAreaInset: 0
        )
        let piles = model.game.state.piles
        let usable = canvas.resolvedArea
        let geometry = model.layout(in: usable)
        let metrics = geometry.metrics
        let held = model.heldCardIDs
        let absent = model.absentCardIDs
        let home = DragReveal.homeFrames(cards: geometry.cards, piles: piles, held: absent)
        let dealingIDs = model.stockDealIDs
        let lingering = model.lingeringFrames().filter { frame in
            !geometry.cards.contains { $0.cardID == frame.cardID }
                && !model.gatheringCardIDs.contains(frame.cardID)
                && !dealingIDs.contains(frame.cardID)
        }
        let lingeringIDs = Set(lingering.map(\.cardID))
        let revealed = home.filter { frame in
            !geometry.cards.contains { $0.cardID == frame.cardID }
                && !lingeringIDs.contains(frame.cardID)
        }
        return canvas.buildMetalScene(
            geometry: geometry,
            piles: piles,
            held: held,
            absent: absent,
            home: home,
            revealed: revealed,
            lingering: lingering,
            gathering: model.suitGather,
            dealing: model.stockDeal,
            dealingIDs: dealingIDs,
            metrics: metrics
        )
    }

    private func buildMetalScene(
        geometry: TableGeometry,
        piles: [Pile],
        held: Set<Int>,
        absent: Set<Int>,
        home: [CardFrame],
        revealed: [CardFrame],
        lingering: [CardFrame],
        gathering: [CardFrame],
        dealing: [StockDealCard],
        dealingIDs: Set<Int>,
        metrics: CardMetrics
    ) -> MetalTableScene {
        var slots: [SlotInstance] = []
        slots.reserveCapacity(geometry.slots.count)
        let showAllSlotsForCascade = model.game.state.won
        for slot in geometry.slots {
            guard piles.indices.contains(slot.pile),
                  showAllSlotsForCascade || DragReveal.showsEmptyOutline(piles[slot.pile], held: absent) else { continue }
            let ring = slotRing(slot)
            let height = min(slot.rect.height, metrics.height)
            slots.append(SlotInstance(
                center: SIMD2(Float(slot.rect.midX), Float(slot.rect.minY + metrics.height / 2)),
                size: SIMD2(Float(slot.rect.width), Float(height)),
                cornerRadius: Float(metrics.corner),
                lineWidth: Float((ring == nil ? 1.2 : 2.5) * metrics.scale),
                fillAlpha: 0.16,
                strokeAlpha: 0.38,
                ringColor: ring.map { FeltUniforms.srgbComponents($0) } ?? .zero
            ))
        }

        var slotGlyphs: [TableDecorator] = []
        for slot in geometry.slots {
            guard piles.indices.contains(slot.pile),
                  showAllSlotsForCascade || DragReveal.showsEmptyOutline(piles[slot.pile], held: absent) else { continue }
            let symbol = model.placeholder(for: slot)
            guard !symbol.isEmpty else { continue }
            slotGlyphs.append(TableDecorator(
                style: .slotSymbol,
                text: symbol,
                center: SIMD2(Float(slot.rect.midX), Float(slot.rect.minY + metrics.height / 2)),
                scale: Float(metrics.scale)
            ))
        }
        let absentFromResting = absent.union(dealingIDs).union(model.gatheringCardIDs)
        let drawnCountsByPile = Dictionary(grouping: geometry.cards, by: \.pile).mapValues(\.count)
        var stackRestingCounts: [Int: Int] = [:]
        for slot in geometry.slots where piles.indices.contains(slot.pile) {
            let isSingleRectStack = (drawnCountsByPile[slot.pile] ?? 0) <= 1
            if isSingleRectStack {
                stackRestingCounts[slot.pile] = DragReveal.restingCards(piles[slot.pile], held: absentFromResting).count
            }
        }

        var pileBadges: [TableDecorator] = []
        for slot in geometry.slots {
            guard let badge = model.badge(for: slot) else { continue }
            let stackBottom = CGFloat(PileStackVolume.bottomThickness(for: stackRestingCounts[slot.pile] ?? 0)) * metrics.scale
            pileBadges.append(TableDecorator(
                style: .pileBadge,
                text: badge,
                center: SIMD2(Float(slot.rect.midX), Float(slot.rect.maxY + 8 * metrics.scale + stackBottom)),
                scale: Float(metrics.scale),
                pileIndex: slot.pile
            ))
        }

        let isClassic = model.profile.cardsetID == AppearanceID.classicCardset && model.hasClassicDeck
        let usesPaperBorder = isClassic
            || model.profile.cardsetID == AppearanceID.builtinCardset
            || model.activeCardset == nil
        let borderAlpha: Float = usesPaperBorder ? 0.28 : 0
        let cardScale = Float(metrics.scale)
        let cardSize = SIMD2<Float>(Float(metrics.width), Float(metrics.height))
        let cornerRadius = Float(metrics.corner)
        let ringWidthBase = Float(max(2, 3 * metrics.scale))

        var entries: [(z: Double, order: Int, instance: CardInstance)] = []
        entries.reserveCapacity(geometry.cards.count + lingering.count + gathering.count + dealing.count + revealed.count)
        var order = 0

        func makeCardInstance(
            _ card: Card,
            frame: CardFrame,
            homeFrames: [CardFrame],
            role: CardRole
        ) -> CardInstance {
            let lifted = role == .hand
            let offset = (role == .keeper || role == .linger) ? .zero : model.presentationOffset(for: frame)
            let covered = isClassic && card.faceUp && (role == .resting || role == .gather) && verticallyCovered(frame, among: homeFrames, metrics: metrics)
            let ring: Color? = {
                if model.isSelected(pile: frame.pile, index: frame.index) { return TableHighlight.selectionColor }
                if model.isDestination(pile: frame.pile, index: frame.index) { return TableHighlight.destinationColor }
                if model.isHinted(pile: frame.pile, index: frame.index) { return TableHighlight.hintColor }
                return nil
            }()
            var instance = CardInstance(
                center: SIMD2(Float(frame.rect.midX + offset.width), Float(frame.rect.midY + offset.height)),
                size: cardSize,
                elevation: lifted ? 1 : 0,
                rotationZ: lifted ? Float(2.0 * .pi / 180.0) : 0,
                scaleX: lifted ? 1.04 : 1,
                scaleY: lifted ? 1.04 : 1,
                cornerRadius: cornerRadius,
                sliceIndex: card.faceUp ? CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank) : CardSliceLayout.backSlice,
                overlaySlice: covered ? CardSliceLayout.coveredSuitSlice(suit: card.suit) : CardInstance.noOverlay,
                ringWidth: ring == nil ? 0 : ringWidthBase,
                highlightColor: ring.map { FeltUniforms.srgbComponents($0) } ?? .zero,
                opacity: 1,
                borderAlpha: borderAlpha,
                cardScale: cardScale,
                flags: lifted ? CardInstance.flagHeld : 0
            )
            instance.cardID = Int32(card.id)
            instance.faceSlice = CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
            if lifted, let drag = model.drag {
                instance.stackIndex = Int32(max(0, frame.index - drag.anchorIndex))
            }
            return instance
        }

        // Physical deck thickness: crisp under-deck paper-edge slices beneath multi-card stacks
        // (Stock, Waste, Foundations, Reserve). Always stationary, strictly behind pile cards and badges.
        for slot in geometry.slots {
            let restingCount = stackRestingCounts[slot.pile] ?? 0
            let baseCenter = SIMD2<Float>(Float(slot.rect.midX), Float(slot.rect.minY + metrics.height / 2))
            let slices = PileStackVolume.makeEdgeSlices(
                slotCenter: baseCenter,
                cardSize: cardSize,
                cornerRadius: cornerRadius,
                cardScale: cardScale,
                restingCount: restingCount,
                pileIndex: slot.pile
            )
            let count = slices.count
            for (idx, slice) in slices.enumerated() {
                let layer = count - idx
                entries.append((slot.z + 0.1 - Double(layer) * 0.01, order, slice))
                order += 1
            }
        }

        for frame in lingering {
            if let card = coveredCard(frame) {
                entries.append((frame.z, order, makeCardInstance(card, frame: frame, homeFrames: home, role: .linger)))
                order += 1
            }
        }
        let revealedIDs = Set(revealed.map(\.cardID))
        if let cover = model.stockDealCover,
           !geometry.cards.contains(where: { $0.cardID == cover.cardID }),
           !revealedIDs.contains(cover.cardID),
           !lingering.contains(where: { $0.cardID == cover.cardID }),
           !dealingIDs.contains(cover.cardID),
           let card = coveredCard(cover) {
            entries.append((cover.z, order, makeCardInstance(card, frame: cover, homeFrames: home, role: .linger)))
            order += 1
        }
        for frame in geometry.cards {
            if !model.gatheringCardIDs.contains(frame.cardID),
               !dealingIDs.contains(frame.cardID),
               !held.contains(frame.cardID),
               let card = model.card(at: frame) {
                entries.append((model.stackOrder(for: frame), order, makeCardInstance(card, frame: frame, homeFrames: home, role: .resting)))
                order += 1
            }
        }
        for frame in gathering {
            if let card = model.card(id: frame.cardID) {
                entries.append((CardStacking.flight + frame.z, order, makeCardInstance(card, frame: frame, homeFrames: gathering, role: .gather)))
                order += 1
            }
        }
        for item in dealing {
            let visual = item.visualCard
            var inst = CardInstance(
                center: SIMD2(Float(item.rect.midX), Float(item.rect.midY)),
                size: cardSize,
                elevation: 0.35,
                rotationZ: 0,
                scaleX: 1,
                scaleY: 1,
                cornerRadius: cornerRadius,
                sliceIndex: visual.faceUp ? CardSliceLayout.faceSlice(suit: visual.suit, rank: visual.rank) : CardSliceLayout.backSlice,
                overlaySlice: CardInstance.noOverlay,
                ringWidth: 0,
                highlightColor: .zero,
                opacity: 1,
                borderAlpha: borderAlpha,
                cardScale: cardScale,
                flags: 0
            )
            inst.cardID = Int32(item.cardID)
            inst.faceSlice = CardSliceLayout.faceSlice(suit: item.card.suit, rank: item.card.rank)
            entries.append((CardStacking.flight + 100 + item.z, order, inst))
            order += 1
        }
        for frame in revealed {
            if let card = model.card(at: frame) {
                entries.append((frame.z, order, makeCardInstance(card, frame: frame, homeFrames: home, role: .linger)))
                order += 1
            }
        }
        for frame in geometry.cards {
            if held.contains(frame.cardID), let card = model.card(at: frame) {
                entries.append((model.stackOrder(for: frame), order, makeCardInstance(card, frame: frame, homeFrames: home, role: .hand)))
                order += 1
            }
        }

        entries.sort { lhs, rhs in
            if lhs.z != rhs.z { return lhs.z < rhs.z }
            return lhs.order < rhs.order
        }
        // Dragged (held) and flying cards sort above CardStacking.flight; they are drawn last,
        // after the pile count badges.
        let instances = entries.map { entry -> CardInstance in
            var instance = entry.instance
            if entry.z >= CardStacking.flight {
                instance.flags |= CardInstance.flagMoving
            }
            return instance
        }
        var scene = MetalTableScene(slots: slots, slotGlyphs: slotGlyphs, cards: instances, pileBadges: pileBadges)
        scene.won = model.game.state.won
        scene.spawnTransitions = model.spawnTransitions
        scene.dealSerial = model.dealSerial
        scene.dealOrigin = dealOrigin(geometry: geometry)
        scene.dealPlan = buildDealPlan(geometry: geometry, piles: piles)
        scene.canvasSize = SIMD2(Float(max(geometry.size.width, model.tableArea.width)), Float(max(geometry.size.height, model.tableArea.height)))
        if scene.won {
            let cascade = victoryCascadeData(geometry: geometry, cardSize: cardSize, cornerRadius: cornerRadius, borderAlpha: borderAlpha, cardScale: cardScale)
            scene.victoryPiles = cascade.piles
            scene.victoryCards = cascade.launchers
        }
        return scene
    }

    /// Staged deal plan: Stage 0 = face-down non-waste cards (row-by-row left-to-right),
    /// Stage 1 = face-up non-waste cards (left-to-right), Stage 2 = waste cards (dealt last).
    /// Stock/talon cards stay on the stock and are not part of the flight plan.
    private func buildDealPlan(geometry: TableGeometry, piles: [Pile]) -> [Int32: DealCardPlan] {
        var talonPiles = Set(model.game.layout.talon)
        var wastePiles = Set(model.game.layout.waste)
        for (index, pile) in piles.enumerated() {
            if pile.kind == .talon { talonPiles.insert(index) }
            if pile.kind == .waste { wastePiles.insert(index) }
        }
        var stage0: [CardFrame] = []
        var stage1: [CardFrame] = []
        var stage2: [CardFrame] = []
        for frame in geometry.cards {
            guard !talonPiles.contains(frame.pile) else { continue }
            guard let card = model.card(at: frame) else { continue }
            if wastePiles.contains(frame.pile) {
                stage2.append(frame)
            } else if !card.faceUp {
                stage0.append(frame)
            } else {
                stage1.append(frame)
            }
        }
        let sortRowMajor: (CardFrame, CardFrame) -> Bool = { lhs, rhs in
            if lhs.index != rhs.index { return lhs.index < rhs.index }
            if lhs.pile != rhs.pile { return lhs.pile < rhs.pile }
            return lhs.cardID < rhs.cardID
        }
        stage0.sort(by: sortRowMajor)
        stage1.sort(by: sortRowMajor)
        stage2.sort(by: sortRowMajor)

        var plan: [Int32: DealCardPlan] = [:]
        plan.reserveCapacity(stage0.count + stage1.count + stage2.count)
        for (i, frame) in stage0.enumerated() {
            plan[Int32(frame.cardID)] = DealCardPlan(stage: 0, order: i)
        }
        for (i, frame) in stage1.enumerated() {
            plan[Int32(frame.cardID)] = DealCardPlan(stage: 1, order: i)
        }
        for (i, frame) in stage2.enumerated() {
            plan[Int32(frame.cardID)] = DealCardPlan(stage: 2, order: i)
        }
        return plan
    }

    /// Stock / talon slot center, the origin of the staggered initial-deal arcs.
    private func dealOrigin(geometry: TableGeometry) -> SIMD2<Float>? {
        let piles = model.game.state.piles
        let talon = model.game.layout.talon.first ?? piles.firstIndex { $0.kind == .talon }
        if let talon {
            if let slot = geometry.slots.first(where: { $0.pile == talon }) {
                return SIMD2(Float(slot.rect.midX), Float(slot.rect.midY))
            }
            if let card = geometry.cards.first(where: { $0.pile == talon }) {
                return SIMD2(Float(card.rect.midX), Float(card.rect.midY))
            }
        }
        // No stock: deal from just above the top-left of the canvas.
        return SIMD2(Float(geometry.metrics.width / 2 + 8), Float(-geometry.metrics.height * 0.6))
    }

    /// Foundation (or fallback) piles and strict top-down round-robin launchers for the victory
    /// cascade: Kings first, then Queens, Jacks, ... down to Aces, emptying every pile cleanly.
    private func victoryCascadeData(
        geometry: TableGeometry,
        cardSize: SIMD2<Float>,
        cornerRadius: Float,
        borderAlpha: Float,
        cardScale: Float
    ) -> (piles: [VictoryPile], launchers: [CardInstance]) {
        let piles = model.game.state.piles
        let metrics = geometry.metrics
        let drawnCountsByPile = Dictionary(grouping: geometry.cards, by: \.pile).mapValues(\.count)
        let frameByCardID = Dictionary(uniqueKeysWithValues: geometry.cards.map { ($0.cardID, $0) })

        func makeVictoryPile(index: Int, pile: Pile) -> VictoryPile? {
            let slot = geometry.slots.first { $0.pile == index }
            let top = geometry.cards.last { $0.pile == index }
            guard let baseRect = slot?.rect ?? top?.rect else { return nil }
            let slotCenter = SIMD2<Float>(Float(baseRect.midX), Float(baseRect.minY + metrics.height / 2))
            let isSingleRectStack = (drawnCountsByPile[index] ?? 0) <= 1
            let badgeBaseY = Float((slot?.rect.maxY ?? baseRect.maxY) + 8 * metrics.scale)
            var cards: [CardInstance] = []
            cards.reserveCapacity(pile.cards.count)
            for card in pile.cards {
                let center: SIMD2<Float>
                if !isSingleRectStack, let frame = frameByCardID[card.id] {
                    center = SIMD2(Float(frame.rect.midX), Float(frame.rect.midY))
                } else {
                    center = slotCenter
                }
                let face = CardSliceLayout.faceSlice(suit: card.suit, rank: card.rank)
                var inst = CardInstance(
                    center: center,
                    size: cardSize,
                    cornerRadius: cornerRadius,
                    sliceIndex: card.faceUp ? face : CardSliceLayout.backSlice,
                    borderAlpha: borderAlpha,
                    cardScale: cardScale
                )
                inst.cardID = Int32(card.id)
                inst.faceSlice = face
                cards.append(inst)
            }
            return VictoryPile(
                pileIndex: index,
                cards: cards,
                slotCenter: slotCenter,
                cardSize: cardSize,
                cornerRadius: cornerRadius,
                cardScale: cardScale,
                isSingleRectStack: isSingleRectStack,
                badgeBaseY: badgeBaseY
            )
        }

        var victoryPiles: [VictoryPile] = []
        for (index, pile) in piles.enumerated() where pile.kind == .foundation && !pile.cards.isEmpty {
            if let vp = makeVictoryPile(index: index, pile: pile) {
                victoryPiles.append(vp)
            }
        }
        if victoryPiles.isEmpty {
            // Games that finish without cards on foundations (Spider-style gathers, Yukon variants,
            // Pyramid clearance, and similar): launch from every occupied pile instead, tableau
            // columns first, then the remaining piles, so the celebration still plays.
            let order: [PileKind] = [.tableau, .reserve, .freeCell, .waste, .talon]
            for kind in order {
                for (index, pile) in piles.enumerated() where pile.kind == kind && !pile.cards.isEmpty {
                    if let vp = makeVictoryPile(index: index, pile: pile) {
                        victoryPiles.append(vp)
                    }
                }
            }
        }
        guard !victoryPiles.isEmpty else { return ([], []) }

        var launchers: [CardInstance] = []
        let deepest = victoryPiles.map { $0.cards.count }.max() ?? 0
        for depth in 0..<deepest {
            for vp in victoryPiles {
                let i = vp.cards.count - 1 - depth
                guard i >= 0 else { continue }
                var inst = vp.cards[i]
                inst.sliceIndex = inst.faceSlice
                launchers.append(inst)
            }
        }
        return (victoryPiles, launchers)
    }

    /// Invisible accessibility copy of the empty-slot glyph. The glyph itself is drawn inside
    /// the Metal pass, under every card, so a dragged card never shows a slot symbol through it.
    @ViewBuilder
    private func metalSlotSymbolView(_ slot: SlotFrame, metrics: CardMetrics) -> some View {
        let symbol = model.placeholder(for: slot)
        if !symbol.isEmpty {
            Text(symbol)
                .font(.system(size: (symbol.count > 1 ? 18 : 26) * metrics.scale, weight: .semibold, design: .serif))
                .foregroundStyle(Color.clear)
                .frame(width: slot.rect.width, height: min(slot.rect.height, metrics.height))
                .position(x: slot.rect.midX, y: slot.rect.minY + metrics.height / 2)
                .allowsHitTesting(false)
                .animation(nil, value: metrics.scale)
        }
    }

    /// Invisible layout marker and accessibility proxy for a Metal-rendered card.
    @ViewBuilder
    private func metalCardMarker(_ card: Card, frame: CardFrame, metrics: CardMetrics, role: CardRole) -> some View {
        let offset = role == .linger ? .zero : model.presentationOffset(for: frame)
        Color.clear
            .frame(width: metrics.width, height: metrics.height)
            .background {
                if role == .resting {
                    FrameMarker(name: "card.\(frame.pile).\(frame.index)")
                } else if role == .linger {
                    FrameMarker(name: "card.linger.\(frame.cardID)")
                }
            }
            .position(x: frame.rect.midX, y: frame.rect.midY)
            .offset(offset)
            .allowsHitTesting(false)
            .accessibilityLabel(card.faceUp ? card.named(model.catalogLanguage) : StringCatalog.text("card.faceDown", model.catalogLanguage))
    }

    private var resolvedArea: CGSize {
        area.width > 40 && area.height > 40 ? area : model.tableArea
    }

    /// Every card uses the same view stack so a deal can animate the view from the stock
    /// to the waste. Clicks are read from the canvas view, not from a SwiftUI gesture.
    @ViewBuilder
    private func slotView(_ slot: SlotFrame, metrics: CardMetrics) -> some View {
        EmptySlot(
            symbol: model.placeholder(for: slot),
            ring: slotRing(slot),
            metrics: metrics
        )
        .frame(width: slot.rect.width, height: min(slot.rect.height, metrics.height))
        .position(x: slot.rect.midX, y: slot.rect.minY + metrics.height / 2)
        .animation(nil, value: metrics.scale)
        .zIndex(slot.z)
    }

    private enum CardRole {
        /// Sitting on the table, including a card revealed under the hand.
        case resting
        /// The original view, kept in place while the hand copy follows the pointer. It does not paint.
        case keeper
        /// The copy that follows the pointer.
        case hand
        /// A card the next card is covering. It stays fully drawn until the card on top has arrived.
        case linger
        /// A completed Spider suit gathering on its column, then the Ace flying home.
        case gather
    }

    /// A covered card is still in its pile, just no longer the one the layout draws.
    private func coveredCard(_ frame: CardFrame) -> Card? {
        if let card = model.card(at: frame) { return card }
        for pile in model.game.state.piles {
            if let card = pile.cards.first(where: { $0.id == frame.cardID }) {
                return card
            }
        }
        return nil
    }

    private func slotRing(_ slot: SlotFrame) -> Color? {
        if model.isDestination(pile: slot.pile, index: nil) { return TableHighlight.destinationColor }
        if model.isHinted(pile: slot.pile, index: nil) { return TableHighlight.hintColor }
        return nil
    }

    @ViewBuilder
    private func placedCard(_ card: Card, frame: CardFrame, home: [CardFrame], metrics: CardMetrics, role: CardRole) -> some View {
        let faceImage = model.faceImage(for: card)
        let hidden = role == .keeper
        // The hand lifts while it follows the pointer. A card settling into a slot only eases
        // its position; a scale and shadow popping on at the drop reads as a hitch.
        let lifted = role == .hand
        let chrome = CardChrome(
            card: card,
            theme: model.theme,
            language: model.catalogLanguage,
            faceImage: faceImage,
            backImage: model.backImage(),
            classicFace: model.profile.cardsetID == AppearanceID.classicCardset && faceImage != nil,
            covered: card.faceUp && (role == .resting || role == .gather) && verticallyCovered(frame, among: home, metrics: metrics),
            selected: model.isSelected(pile: frame.pile, index: frame.index),
            hinted: model.isHinted(pile: frame.pile, index: frame.index),
            destination: model.isDestination(pile: frame.pile, index: frame.index),
            lifted: lifted,
            metrics: metrics
        )
        .compositingGroup()
        .opacity(hidden ? 0 : 1)
        .background {
            if role == .resting {
                FrameMarker(name: "card.\(frame.pile).\(frame.index)")
            } else if role == .linger {
                FrameMarker(name: "card.linger.\(frame.cardID)")
            }
        }
        .position(x: frame.rect.midX, y: frame.rect.midY)
        // Scale changes with the sidebar. `nil` keeps that motion on the sidebar's curve instead of
        // starting a second ease that lags and then catches up. A deal or a move does not change the
        // scale, so the flight transaction still eases the card.
        .animation(nil, value: metrics.scale)
        .offset(role == .keeper || role == .linger ? .zero : model.presentationOffset(for: frame))
        .zIndex(role == .keeper || role == .linger ? frame.z : (role == .gather ? CardStacking.flight + frame.z : model.stackOrder(for: frame)))
        let presence = CardPresence(linger: role == .linger, hidden: hidden)
        chrome
            .allowsHitTesting(false)
            .modifier(presence)
    }

    /// A stock draw flips on the stock, then slides to the waste. The layout already holds the dealt cards.
    @ViewBuilder
    private func stockDealCard(_ item: StockDealCard, metrics: CardMetrics) -> some View {
        let visual = item.visualCard
        let faceImage = visual.faceUp ? model.faceImage(for: visual) : nil
        let chrome = CardChrome(
            card: visual,
            theme: model.theme,
            language: model.catalogLanguage,
            faceImage: faceImage,
            backImage: model.backImage(),
            classicFace: visual.faceUp && model.profile.cardsetID == AppearanceID.classicCardset && faceImage != nil,
            covered: false,
            selected: false,
            hinted: false,
            destination: false,
            lifted: false,
            metrics: metrics
        )
        .compositingGroup()
        .scaleEffect(x: max(item.flipScale, 0.02), y: 1, anchor: .center)
        .background {
            FrameMarker(name: "card.deal.\(item.cardID)")
        }
        .position(x: item.rect.midX, y: item.rect.midY)
        .zIndex(CardStacking.flight + item.z)
        chrome
            .allowsHitTesting(false)
            .modifier(CardPresence(linger: false, hidden: false))
    }

    /// A later card in the same column hides everything below the fan offset.
    /// Cards in the hand are not in `home`, so the card they covered is drawn in full.
    private func verticallyCovered(_ frame: CardFrame, among home: [CardFrame], metrics: CardMetrics) -> Bool {
        guard let below = home.first(where: { $0.pile == frame.pile && $0.index == frame.index + 1 }) else {
            return false
        }
        let dy = below.rect.minY - frame.rect.minY
        let sameColumn = abs(below.rect.minX - frame.rect.minX) < max(2, metrics.width * 0.02)
        return sameColumn && dy > 1 && dy < metrics.height
    }
}

private struct CardChrome: View {
    var card: Card
    var theme: FeltTheme
    var language: CatalogLanguage
    var faceImage: NSImage?
    var backImage: NSImage?
    var classicFace: Bool
    var covered: Bool
    var selected: Bool
    var hinted: Bool
    var destination: Bool
    var lifted: Bool
    var metrics: CardMetrics

    var body: some View {
        cardBody
            .overlay {
                RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                    .strokeBorder(ring ?? .clear, lineWidth: ring == nil ? 0 : max(2, 3 * metrics.scale))
            }
            .shadow(
                color: .black.opacity(lifted ? 0.45 : 0.30),
                radius: (lifted ? 16 : 3) * metrics.scale,
                y: (lifted ? 10 : 2) * metrics.scale
            )
            .scaleEffect(lifted ? 1.04 : 1)
            .rotationEffect(.degrees(lifted ? 2 : 0))
    }

    @ViewBuilder
    private var cardBody: some View {
        if classicFace, let faceImage {
            ClassicCardFace(card: card, image: faceImage, covered: covered, language: language, metrics: metrics)
        } else if card.faceUp, let faceImage {
            scaledCard(faceImage)
        } else if !card.faceUp, let backImage {
            scaledCard(backImage)
        } else {
            CardFace(card: card, theme: theme, language: language, metrics: metrics)
        }
    }

    private func scaledCard(_ image: NSImage) -> some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: metrics.width, height: metrics.height)
            .clipShape(RoundedRectangle(cornerRadius: metrics.corner, style: .continuous))
            .accessibilityLabel(card.faceUp ? card.named(language) : StringCatalog.text("card.faceDown", language))
    }

    private var ring: Color? {
        if selected { return TableHighlight.selectionColor }
        if destination { return TableHighlight.destinationColor }
        if hinted { return TableHighlight.hintColor }
        return nil
    }
}

/// Classic faces are transparent ink. The white frame, border, and table shadow make the card.
/// A covered cascade card keeps a suit in the top-right, where the fan still shows.
private struct ClassicCardFace: View {
    var card: Card
    var image: NSImage
    var covered: Bool
    var language: CatalogLanguage
    var metrics: CardMetrics

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                .fill(Self.paper)
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .padding(.horizontal, 5 * metrics.scale)
                .padding(.vertical, 4 * metrics.scale)
            if covered {
                CoveredSuitMark(suit: card.suit, scale: metrics.scale)
            }
        }
        .frame(width: metrics.width, height: metrics.height)
        .clipShape(RoundedRectangle(cornerRadius: metrics.corner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                .strokeBorder(Color.black.opacity(0.28), lineWidth: max(1, metrics.scale))
        }
        .accessibilityLabel(card.named(language))
    }

    fileprivate static let paper = Color(red: 0.99, green: 0.98, blue: 0.96)
}

private struct CoveredSuitMark: View {
    var suit: Suit
    var scale: CGFloat

    private var ink: Color {
        suit.isRed
            ? Color(red: 0.76, green: 0.09, blue: 0.16)
            : Color(red: 0.10, green: 0.11, blue: 0.14)
    }

    var body: some View {
        Text(suit.symbol)
            .font(.system(size: 13 * scale, weight: .bold))
            .foregroundStyle(ink)
            .shadow(color: ClassicCardFace.paper, radius: scale)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, scale)
            .padding(.trailing, 4 * scale)
    }
}

private struct EmptySlot: View {
    var symbol: String
    var ring: Color?
    var metrics: CardMetrics

    var body: some View {
        RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
            .fill(Color.black.opacity(0.16))
            .overlay {
                RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                    .strokeBorder(
                        ring ?? Color.white.opacity(0.38),
                        lineWidth: (ring == nil ? 1.2 : 2.5) * metrics.scale
                    )
            }
            .overlay {
                Text(symbol)
                    .font(.system(size: (symbol.count > 1 ? 18 : 26) * metrics.scale, weight: .semibold, design: .serif))
                    .foregroundStyle(.white.opacity(0.62))
            }
    }
}

struct FeltBackground: View {
    var theme: FeltTheme
    var tile: NSImage?
    var scale: TileScale

    var body: some View {
        GeometryReader { proxy in
            let bounds = proxy.size
            ZStack {
                RadialGradient(
                    colors: [theme.highlight, theme.base],
                    center: .center,
                    startRadius: 40,
                    endRadius: 980
                )
                if let tile {
                    tileView(tile, in: bounds)
                }
            }
            .frame(width: bounds.width, height: bounds.height)
            .clipped()
        }
        .ignoresSafeArea()
    }

    @ViewBuilder
    private func tileView(_ tile: NSImage, in bounds: CGSize) -> some View {
        switch scale {
        case .tile:
            Image(nsImage: tile)
                .resizable(resizingMode: .tile)
                .frame(width: bounds.width, height: bounds.height)
        case .stretch:
            Image(nsImage: tile)
                .resizable()
                .frame(width: bounds.width, height: bounds.height)
        case .aspect:
            let frame = TableTileFrame.cover(imageSize: tile.size, bounds: bounds)
            Image(nsImage: tile)
                .resizable()
                .frame(width: frame.width, height: frame.height)
                .frame(width: bounds.width, height: bounds.height)
                .clipped()
        }
    }
}

/// A native picker, so the menu (sidebar popup or menu bar submenu) marks the active choice
/// with the system checkmark. A custom label with a checkmark image lost that mark.
struct CardsetPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private var selection: Binding<String> {
        Binding(
            get: { model.profile.cardsetID },
            set: { id in
                MainActor.assumeIsolated {
                    model.selectCardset(id)
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("toolbar.cardset"), selection: selection) {
            Text(model.text("settings.builtinCards")).tag(AppearanceID.builtinCardset)
            if model.hasClassicDeck {
                Text(model.text("settings.classicCards")).tag(AppearanceID.classicCardset)
            }
            let discovered = model.library.cardsets.filter {
                $0.id != AppearanceID.builtinCardset && $0.id != AppearanceID.classicCardset
            }
            if !discovered.isEmpty {
                Divider()
                ForEach(discovered) { cardset in
                    Text(cardset.name).tag(cardset.id)
                }
            }
        }
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.cardset"))
    }
}

struct TablePicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private var selection: Binding<String> {
        Binding(
            get: { model.profile.tableID },
            set: { id in
                MainActor.assumeIsolated {
                    if let theme = FeltTheme.allCases.first(where: { AppearanceID.felt($0.rawValue) == id }) {
                        model.selectFelt(theme)
                    } else if let tile = model.library.tiles.first(where: { AppearanceID.tile($0.id) == id }) {
                        model.selectTile(tile)
                    }
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("toolbar.table"), selection: selection) {
            Section(model.text("settings.feltThemes")) {
                ForEach(FeltTheme.allCases) { theme in
                    Text(model.feltTitle(theme)).tag(AppearanceID.felt(theme.rawValue))
                }
            }
            if !model.library.tiles.isEmpty {
                Section(model.text("settings.tiles")) {
                    ForEach(model.library.tiles) { tile in
                        Text(tile.name).tag(AppearanceID.tile(tile.id))
                    }
                }
            }
        }
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.table"))
    }
}

struct SoundPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    var body: some View {
        if inSidebar {
            SettingsSwitchRow(
                title: model.text("toolbar.sound"),
                help: model.text("toolbar.sound"),
                isOn: model.profile.soundEnabled,
                marker: "sidebar.sound"
            ) { model.setSoundEnabled($0) }
        } else {
            Toggle(
                model.text("toolbar.sound"),
                isOn: Binding(
                    get: { model.profile.soundEnabled },
                    set: { value in
                        MainActor.assumeIsolated {
                            model.setSoundEnabled(value)
                        }
                    }
                )
            )
        }
    }
}

struct SoundSetPicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    private var selection: Binding<CardSoundSet> {
        Binding(
            get: { model.profile.soundSet },
            set: { set in
                MainActor.assumeIsolated {
                    model.setSoundSet(set)
                }
            }
        )
    }

    var body: some View {
        Picker(model.text("settings.soundSet"), selection: selection) {
            ForEach(CardSoundSet.allCases, id: \.self) { set in
                Text(model.soundSetTitle(set)).tag(set)
            }
        }
        .modifier(SidebarMenuChrome(inSidebar: inSidebar, marker: "sidebar.soundSet"))
    }
}

struct HintModePicker: View {
    @Bindable var model: AppModel
    var inSidebar: Bool = false

    var body: some View {
        if inSidebar {
            SettingsSwitchRow(
                title: model.text("settings.automaticHints"),
                help: model.text("settings.automaticHintsHelp"),
                isOn: model.profile.automaticHints,
                marker: "sidebar.automaticHints"
            ) { model.setAutomaticHints($0) }
        } else {
            Toggle(
                model.text("settings.automaticHints"),
                isOn: Binding(
                    get: { model.profile.automaticHints },
                    set: { value in
                        MainActor.assumeIsolated {
                            model.setAutomaticHints(value)
                        }
                    }
                )
            )
        }
    }
}

/// The name of a setting on the left, and the system I/O switch on the right.
struct SettingsSwitchRow: View {
    var title: String
    var help: String
    var isOn: Bool
    var enabled: Bool = true
    var marker: String
    var set: @MainActor (Bool) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .foregroundStyle(Color(nsColor: enabled ? .labelColor : .secondaryLabelColor))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Toggle(
                title,
                isOn: Binding(
                    get: { isOn },
                    set: { value in
                        MainActor.assumeIsolated {
                            set(value)
                        }
                    }
                )
            )
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.regular)
            .disabled(!enabled)
            .accessibilityLabel(title)
        }
        .frame(maxWidth: .infinity, minHeight: 28, alignment: .center)
        .padding(.horizontal, 12)
        .help(help)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(marker)
        .background(FrameMarker(name: marker))
    }
}

/// A chooser keeps its native menu picker. In the sidebar it spans the column at the regular size.
/// No glass is drawn behind it: the sidebar is already Liquid Glass, and glass on glass muddies both.
private struct SidebarMenuChrome: ViewModifier {
    var inSidebar: Bool
    var marker: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if inSidebar {
            content
                .pickerStyle(.menu)
                .controlSize(.regular)
                .labelsHidden()
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(FrameMarker(name: marker))
        } else {
            content
        }
    }
}

/// A written table message. Milky and large, centered, so it can be read over the felt and the cards.
enum TableStatusChrome {
    /// A callout is 16 points. The message is larger than that.
    static let fontSize: CGFloat = 22
    /// The previous plate was black at 28% opacity.
    static let fillOpacity: CGFloat = 1
    static let fillRed: CGFloat = 0.98
    static let fillGreen: CGFloat = 0.98
    static let fillBlue: CGFloat = 0.96
    static let textRed: CGFloat = 0.07
    static let textGreen: CGFloat = 0.08
    static let textBlue: CGFloat = 0.10
    static let cornerRadius: CGFloat = 18
    /// Review 25f: a light tint on the regular glass, so the hint plate is less transparent than
    /// the other glass plates and the dark text stays easy to read over the cards and the felt.
    static let plateTint = Color.white.opacity(0.5)
    static let maxTextWidth: CGFloat = 460
    static let alignment: Alignment = .center

    static var fill: Color {
        Color(red: fillRed, green: fillGreen, blue: fillBlue)
    }

    static var foreground: Color {
        Color(red: textRed, green: textGreen, blue: textBlue)
    }
}

struct TableStatusMessage: View {
    var text: String

    var body: some View {
        Text(text)
            .font(.system(size: TableStatusChrome.fontSize, weight: .semibold))
            .foregroundStyle(TableStatusChrome.foreground)
            .multilineTextAlignment(.center)
            .lineSpacing(2)
            .lineLimit(4)
            .frame(maxWidth: TableStatusChrome.maxTextWidth)
            .padding(.horizontal, 22)
            .padding(.vertical, 16)
            // Review 25c: Liquid Glass plate; the text keeps its dark ink.
            // Review 25d: regular glass without the light tint. Clear glass let the card faces show through and hurt the text.
            .glassEffect(.regular.tint(TableStatusChrome.plateTint), in: RoundedRectangle(cornerRadius: TableStatusChrome.cornerRadius, style: .continuous))
            .environment(\.colorScheme, .light)
            .background(FrameMarker(name: "table.status"))
    }
}

/// A written settings row. The title is the control, so a menu and the sidebar show the same words.
struct SettingsLabel: View {
    var title: String

    var body: some View {
        Text(title)
            .foregroundStyle(Color(nsColor: .labelColor))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Solid overlap: a covered pile stays solid, and a card that is returning home does not
/// crossfade into place.
private struct CardPresence: ViewModifier {
    var linger: Bool
    var hidden: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if linger {
            content
                .transition(.identity)
                .transaction { $0.disablesAnimations = true }
        } else {
            content
                .transition(.identity)
                .animation(nil, value: hidden)
        }
    }
}

private struct WinOverlay: View {
    var model: AppModel

    var body: some View {
        ZStack {
            WinSparkle()
                .allowsHitTesting(false)
            VStack(spacing: 8) {
                Text(model.text("win.title"))
                    .font(.system(size: 36, weight: .semibold, design: .serif))
                    .foregroundStyle(WinCardChrome.titleColor)
                Text(model.winDetail())
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(WinCardChrome.detailColor)
                Button(model.text("toolbar.newDeal")) { model.newDealFromWinCard() }
                    .buttonStyle(.glassProminent)
                    .buttonBorderShape(.capsule)
                    .keyboardShortcut(.defaultAction)
                    .padding(.top, 4)
            }
            .padding(28)
            // Review 25c: Liquid Glass card.
            .glassEffect(.regular.tint(WinCardChrome.fillColor.opacity(0.35)), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .environment(\.colorScheme, .light)
        }
    }
}

private struct WinSparkle: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 120.0)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let symbols = ["♠", "♥", "♦", "♣"]
                for index in 0..<16 {
                    let phase = time * 0.35 + Double(index) * 0.55
                    let x = (sin(phase) * 0.42 + 0.5) * size.width
                    let travel = (time * 36 + Double(index) * 48).truncatingRemainder(dividingBy: size.height + 40)
                    let y = travel - 20
                    let symbol = symbols[index % symbols.count]
                    let alpha = 0.28 + 0.25 * abs(sin(phase))
                    context.draw(
                        Text(symbol)
                            .font(.system(size: 22))
                            .foregroundColor(.white.opacity(alpha)),
                        at: CGPoint(x: x, y: y)
                    )
                }
            }
        }
    }
}

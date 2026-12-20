import AppKit
import SwiftUI
import PySolEngine

struct TableScreen: View {
    @Bindable var model: AppModel

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let proposed = proxy.size
                let width = model.columnSpan?.layoutWidth(proposed: proposed.width) ?? proposed.width
                let area = CGSize(width: width, height: proposed.height)
                ScrollView([.horizontal, .vertical]) {
                    // Identity follows the ruleset so a switch never diffs the previous game's slots.
                    TableCanvas(model: model, area: area)
                        .id(model.game.metadata.id)
                        .coordinateSpace(name: "table")
                }
                .background {
                    FeltBackground(theme: model.theme, tile: model.tileImage(), scale: model.activeTile?.scale ?? .tile)
                }
                .onChange(of: area, initial: true) { _, newValue in
                    model.updateTableArea(newValue)
                }
                .background {
                    ColumnSpanProbe { model.noteColumnSpan($0) }
                }
            }
            if let note = model.statusNote {
                VStack {
                    Text(note)
                        .font(.callout)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.28), in: Capsule())
                        .padding(.top, 8)
                    Spacer()
                }
                .allowsHitTesting(false)
            }
            if model.game.state.won {
                WinOverlay(model: model)
            }
        }
        .navigationTitle(model.gameTitle(model.game.metadata))
        .toolbar { TableToolbar(model: model) }
    }
}

/// Reads the detail column of the enclosing split view. While the sidebar opens, that
/// column keeps its old width and moves right; the width still inside the window is what
/// the cards need.
private struct ColumnSpanProbe: NSViewRepresentable {
    var onChange: (TableColumnSpan) -> Void

    func makeNSView(context: Context) -> ColumnSpanView {
        let view = ColumnSpanView()
        view.onChange = onChange
        return view
    }

    func updateNSView(_ nsView: ColumnSpanView, context: Context) {
        nsView.onChange = onChange
    }
}

final class ColumnSpanView: NSView {
    var onChange: (TableColumnSpan) -> Void = { _ in }
    private var timer: Timer?
    private var last: TableColumnSpan?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        timer?.invalidate()
        timer = nil
        guard window != nil else { return }
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.sample()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        sample()
    }

    private func sample() {
        guard let span = TableColumnSpan.measure(from: self) else { return }
        if let last,
           abs(last.visibleWidth - span.visibleWidth) < 0.5,
           abs(last.columnWidth - span.columnWidth) < 0.5 {
            return
        }
        last = span
        onChange(span)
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
}

private struct TableToolbar: ToolbarContent {
    @Bindable var model: AppModel

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .navigation) {
            Button {
                model.newDeal()
            } label: {
                Label(model.text("toolbar.newDeal"), systemImage: "plus.rectangle.on.rectangle")
            }
            .help(model.text("toolbar.newDeal"))
            Button {
                model.restartDeal()
            } label: {
                Label(model.text("toolbar.restartDeal"), systemImage: "arrow.counterclockwise")
            }
            .help(model.text("toolbar.restartDeal"))
            Button {
                model.surpriseMe()
            } label: {
                Label(model.text("toolbar.surprise"), systemImage: "dice")
            }
            .help(model.text("toolbar.surpriseHelp"))
            .disabled(model.isReplaying)
            HStack(spacing: 4) {
                Text(model.text("toolbar.deal"))
                    .foregroundStyle(.secondary)
                TextField(model.text("toolbar.deal"), text: $model.dealField)
                    .frame(width: 64)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { model.commitDealField() }
            }
        }
        ToolbarItem(placement: .principal) {
            HStack(spacing: 14) {
                Text(model.movesLabel(model.game.state.moveCount))
                Text(model.timeText)
                    .monospacedDigit()
                if model.game.state.maxRounds != 1 {
                    Text(model.passLabel(model.game.state.round))
                }
                Text(model.scoreLabel(model.game.state.score))
            }
            .font(.callout)
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                model.undo()
            } label: {
                Label(model.text("toolbar.undo"), systemImage: "arrow.uturn.backward")
            }
            .help(model.text("toolbar.undo"))
            .disabled(!model.canUndo)
            Button {
                model.redo()
            } label: {
                Label(model.text("toolbar.redo"), systemImage: "arrow.uturn.forward")
            }
            .help(model.text("toolbar.redo"))
            .disabled(!model.canRedo)
            Button {
                model.showHint()
            } label: {
                Label(model.text("toolbar.hint"), systemImage: "lightbulb")
            }
            .help(model.text("toolbar.hint"))
            .disabled(model.isReplaying || model.game.state.won)
            Button {
                model.autoComplete()
            } label: {
                Label(model.text("toolbar.autoComplete"), systemImage: "checkmark.circle")
            }
            .help(model.text("toolbar.autoComplete"))
            .disabled(model.isReplaying || model.game.state.won)
            Button {
                model.presentRules()
            } label: {
                Label(model.text("toolbar.rules"), systemImage: "text.book.closed")
            }
            .help(model.text("toolbar.rules"))
            .popover(isPresented: $model.showRules, arrowEdge: .bottom) {
                RulesPopover(model: model, meta: model.rulesMetadata)
            }
            Button {
                model.showStats = true
            } label: {
                Label(model.text("toolbar.statistics"), systemImage: "chart.bar")
            }
            .help(model.text("toolbar.statistics"))
            CardsetPicker(model: model)
            TablePicker(model: model)
            SoundPicker(model: model)
        }
    }
}

private struct TableCanvas: View {
    var model: AppModel
    var area: CGSize

    var body: some View {
        // One snapshot: slot indices and the pile array come from the same game value.
        let game = model.game
        let piles = game.state.piles
        let usable = resolvedArea
        let geometry = model.layout(in: usable)
        let metrics = geometry.metrics
        let board = CGSize(
            width: max(geometry.size.width, usable.width),
            height: max(geometry.size.height, usable.height)
        )
        return ZStack(alignment: .topLeading) {
            Color.white.opacity(0.001)
                .frame(width: board.width, height: board.height)
                .onTapGesture { model.performClick(nil) }
            ForEach(geometry.slots) { slot in
                if piles.indices.contains(slot.pile), piles[slot.pile].cards.isEmpty {
                    slotView(slot, metrics: metrics)
                }
            }
            ForEach(geometry.cards) { frame in
                if let card = model.card(at: frame) {
                    cardView(card, frame: frame, geometry: geometry)
                }
            }
            ForEach(geometry.slots) { slot in
                if let badge = model.badge(for: slot) {
                    Text(badge)
                        .font(.system(size: max(9, 11 * metrics.scale), weight: .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5 * metrics.scale)
                        .padding(.vertical, 1 * metrics.scale)
                        .background(.black.opacity(0.5), in: Capsule())
                        .position(x: slot.rect.midX, y: slot.rect.maxY + 8 * metrics.scale)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(width: board.width, height: board.height, alignment: .topLeading)
    }

    private var resolvedArea: CGSize {
        area.width > 40 && area.height > 40 ? area : model.tableArea
    }

    /// Every card uses the same gesture stack so a deal can animate the view from the stock
    /// to the waste. There is no double-tap recognizer: that waits ~250–300ms before a
    /// single click. The stock deals inside `receiveTap` before that wait.
    @ViewBuilder
    private func slotView(_ slot: SlotFrame, metrics: CardMetrics) -> some View {
        let hit = TableHit.slot(slot)
        EmptySlot(
            symbol: model.placeholder(for: slot),
            highlighted: model.isDestination(pile: slot.pile, index: nil) || model.isHinted(pile: slot.pile, index: nil),
            metrics: metrics
        )
        .frame(width: slot.rect.width, height: min(slot.rect.height, metrics.height))
        .position(x: slot.rect.midX, y: slot.rect.minY + metrics.height / 2)
        .zIndex(slot.z)
        .onTapGesture { model.receiveTap(hit) }
    }

    @ViewBuilder
    private func cardView(_ card: Card, frame: CardFrame, geometry: TableGeometry) -> some View {
        let hit = TableHit.card(frame)
        let faceImage = model.faceImage(for: card)
        CardChrome(
            card: card,
            theme: model.theme,
            language: model.catalogLanguage,
            faceImage: faceImage,
            backImage: model.backImage(),
            classicFace: model.profile.cardsetID == AppearanceID.classicCardset && faceImage != nil,
            covered: card.faceUp && verticallyCovered(frame, in: geometry),
            selected: model.isSelected(pile: frame.pile, index: frame.index),
            hinted: model.isHinted(pile: frame.pile, index: frame.index),
            destination: model.isDestination(pile: frame.pile, index: frame.index),
            lifted: model.isLifted(frame),
            metrics: geometry.metrics
        )
        .position(x: frame.rect.midX, y: frame.rect.midY)
        .offset(model.presentationOffset(for: frame))
        .zIndex(model.stackOrder(for: frame))
        .onTapGesture { model.receiveTap(hit) }
        .highPriorityGesture(dragGesture(frame, area: resolvedArea))
    }

    private func dragGesture(_ frame: CardFrame, area: CGSize) -> some Gesture {
        // A card that cannot be lifted keeps a huge minimum so a shaky click still deals.
        DragGesture(minimumDistance: model.canDrag(frame) ? 6 : 10_000, coordinateSpace: .named("table"))
            .onChanged { value in
                model.updateDrag(frame: frame, translation: value.translation)
            }
            .onEnded { value in
                model.endDrag(at: value.location, area: area)
            }
    }

    /// A later card in the same column hides everything below the fan offset.
    private func verticallyCovered(_ frame: CardFrame, in geometry: TableGeometry) -> Bool {
        guard let below = geometry.cards.first(where: { $0.pile == frame.pile && $0.index == frame.index + 1 }) else {
            return false
        }
        let dy = below.rect.minY - frame.rect.minY
        let sameColumn = abs(below.rect.minX - frame.rect.minX) < max(2, geometry.metrics.width * 0.02)
        return sameColumn && dy > 1 && dy < geometry.metrics.height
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
        if selected { return Color(red: 0.98, green: 0.82, blue: 0.28) }
        if hinted { return Color(red: 0.55, green: 0.88, blue: 1) }
        if destination { return Color.white.opacity(0.95) }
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
    var highlighted: Bool
    var metrics: CardMetrics

    var body: some View {
        RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
            .fill(Color.black.opacity(0.16))
            .overlay {
                RoundedRectangle(cornerRadius: metrics.corner, style: .continuous)
                    .strokeBorder(
                        highlighted ? Color.white.opacity(0.95) : Color.white.opacity(0.38),
                        lineWidth: (highlighted ? 2.5 : 1.2) * metrics.scale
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

struct CardsetPicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Menu {
            Button {
                model.selectCardset(AppearanceID.builtinCardset)
            } label: {
                AppearanceMark(title: model.text("settings.builtinCards"), on: model.profile.cardsetID == AppearanceID.builtinCardset)
            }
            if model.hasClassicDeck {
                Button {
                    model.selectCardset(AppearanceID.classicCardset)
                } label: {
                    AppearanceMark(title: model.text("settings.classicCards"), on: model.profile.cardsetID == AppearanceID.classicCardset)
                }
            }
            let discovered = model.library.cardsets.filter {
                $0.id != AppearanceID.builtinCardset && $0.id != AppearanceID.classicCardset
            }
            if !discovered.isEmpty {
                Divider()
                ForEach(discovered) { cardset in
                    Button {
                        model.selectCardset(cardset.id)
                    } label: {
                        AppearanceMark(title: cardset.name, on: model.profile.cardsetID == cardset.id)
                    }
                }
            }
        } label: {
            Label(model.text("toolbar.cardset"), systemImage: "rectangle.on.rectangle")
        }
        .help(model.text("toolbar.cardset"))
    }
}

struct TablePicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Menu {
            Section(model.text("settings.feltThemes")) {
                ForEach(FeltTheme.allCases) { theme in
                    Button {
                        model.selectFelt(theme)
                    } label: {
                        AppearanceMark(title: model.feltTitle(theme), on: model.profile.tableID == AppearanceID.felt(theme.rawValue))
                    }
                }
            }
            if !model.library.tiles.isEmpty {
                Section(model.text("settings.tiles")) {
                    ForEach(model.library.tiles) { tile in
                        Button {
                            model.selectTile(tile)
                        } label: {
                            AppearanceMark(title: tile.name, on: model.profile.tableID == AppearanceID.tile(tile.id))
                        }
                    }
                }
            }
        } label: {
            Label(model.text("toolbar.table"), systemImage: "paintpalette")
        }
        .help(model.text("toolbar.table"))
    }
}

struct SoundPicker: View {
    @Bindable var model: AppModel

    var body: some View {
        Button {
            model.setSoundEnabled(!model.profile.soundEnabled)
        } label: {
            Label(
                model.text(model.profile.soundEnabled ? "settings.soundOn" : "settings.soundOff"),
                systemImage: model.profile.soundEnabled ? "speaker.wave.2" : "speaker.slash"
            )
        }
        .help(model.text("toolbar.sound"))
    }
}

private struct AppearanceMark: View {
    var title: String
    var on: Bool

    var body: some View {
        if on {
            Label(title, systemImage: "checkmark")
        } else {
            Text(title)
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
                Text(model.winDetail())
                    .font(.title3.monospacedDigit())
                    .foregroundStyle(.secondary)
                Button(model.text("toolbar.newDeal")) { model.newDeal() }
                    .keyboardShortcut(.defaultAction)
                    .padding(.top, 4)
            }
            .padding(28)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 20, y: 8)
        }
    }
}

private struct WinSparkle: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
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

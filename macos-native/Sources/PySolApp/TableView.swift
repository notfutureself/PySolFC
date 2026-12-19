import AppKit
import SwiftUI
import PySolEngine

struct TableScreen: View {
    @Bindable var model: AppModel

    var body: some View {
        ZStack {
            ScrollView([.horizontal, .vertical]) {
                // Identity follows the ruleset so a switch never diffs the previous game's slots.
                TableCanvas(model: model)
                    .id(model.game.metadata.id)
                    .coordinateSpace(name: "table")
            }
            .background {
                FeltBackground(theme: model.theme, tile: model.tileImage(), scale: model.activeTile?.scale ?? .tile)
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

    var body: some View {
        // One snapshot: slot indices and the pile array come from the same game value.
        let game = model.game
        let piles = game.state.piles
        let geometry = TableGeometry.build(game: game)
        return ZStack(alignment: .topLeading) {
            Color.white.opacity(0.001)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .onTapGesture { model.performClick(nil) }
            ForEach(geometry.slots) { slot in
                if piles.indices.contains(slot.pile), piles[slot.pile].cards.isEmpty {
                    slotView(slot)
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
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(.black.opacity(0.5), in: Capsule())
                        .position(x: slot.rect.midX, y: slot.rect.maxY + 8)
                        .allowsHitTesting(false)
                }
            }
        }
        .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
    }

    /// Every card uses the same gesture stack so a deal can animate the view from the stock
    /// to the waste. There is no double-tap recognizer: that waits ~250–300ms before a
    /// single click. The stock deals inside `receiveTap` before that wait.
    @ViewBuilder
    private func slotView(_ slot: SlotFrame) -> some View {
        let hit = TableHit.slot(slot)
        EmptySlot(
            symbol: model.placeholder(for: slot),
            highlighted: model.isDestination(pile: slot.pile, index: nil) || model.isHinted(pile: slot.pile, index: nil)
        )
        .frame(width: slot.rect.width, height: min(slot.rect.height, CardMetrics.height))
        .position(x: slot.rect.midX, y: slot.rect.minY + CardMetrics.height / 2)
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
            lifted: model.isLifted(frame)
        )
        .position(x: frame.rect.midX, y: frame.rect.midY)
        .offset(model.presentationOffset(for: frame))
        .zIndex(model.stackOrder(for: frame))
        .onTapGesture { model.receiveTap(hit) }
        .highPriorityGesture(dragGesture(frame))
    }

    private func dragGesture(_ frame: CardFrame) -> some Gesture {
        // A card that cannot be lifted keeps a huge minimum so a shaky click still deals.
        DragGesture(minimumDistance: model.canDrag(frame) ? 6 : 10_000, coordinateSpace: .named("table"))
            .onChanged { value in
                model.updateDrag(frame: frame, translation: value.translation)
            }
            .onEnded { value in
                model.endDrag(at: value.location)
            }
    }

    /// A later card in the same column hides everything below the fan offset.
    private func verticallyCovered(_ frame: CardFrame, in geometry: TableGeometry) -> Bool {
        guard let below = geometry.cards.first(where: { $0.pile == frame.pile && $0.index == frame.index + 1 }) else {
            return false
        }
        let dy = below.rect.minY - frame.rect.minY
        let sameColumn = abs(below.rect.minX - frame.rect.minX) < 2
        return sameColumn && dy > 1 && dy < CardMetrics.height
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

    var body: some View {
        cardBody
            .overlay {
                RoundedRectangle(cornerRadius: CardMetrics.corner, style: .continuous)
                    .strokeBorder(ring ?? .clear, lineWidth: ring == nil ? 0 : 3)
            }
            .shadow(color: .black.opacity(lifted ? 0.45 : 0.30), radius: lifted ? 16 : 3, y: lifted ? 10 : 2)
            .scaleEffect(lifted ? 1.04 : 1)
            .rotationEffect(.degrees(lifted ? 2 : 0))
    }

    @ViewBuilder
    private var cardBody: some View {
        if classicFace, let faceImage {
            ClassicCardFace(card: card, image: faceImage, covered: covered, language: language)
        } else if card.faceUp, let faceImage {
            scaledCard(faceImage)
        } else if !card.faceUp, let backImage {
            scaledCard(backImage)
        } else {
            CardFace(card: card, theme: theme, language: language)
        }
    }

    private func scaledCard(_ image: NSImage) -> some View {
        Image(nsImage: image)
            .resizable()
            .interpolation(.high)
            .frame(width: CardMetrics.width, height: CardMetrics.height)
            .clipShape(RoundedRectangle(cornerRadius: CardMetrics.corner, style: .continuous))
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

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: CardMetrics.corner, style: .continuous)
                .fill(Self.paper)
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .padding(.horizontal, 5)
                .padding(.vertical, 4)
            if covered {
                CoveredSuitMark(suit: card.suit)
            }
        }
        .frame(width: CardMetrics.width, height: CardMetrics.height)
        .clipShape(RoundedRectangle(cornerRadius: CardMetrics.corner, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CardMetrics.corner, style: .continuous)
                .strokeBorder(Color.black.opacity(0.28), lineWidth: 1)
        }
        .accessibilityLabel(card.named(language))
    }

    fileprivate static let paper = Color(red: 0.99, green: 0.98, blue: 0.96)
}

private struct CoveredSuitMark: View {
    var suit: Suit

    private var ink: Color {
        suit.isRed
            ? Color(red: 0.76, green: 0.09, blue: 0.16)
            : Color(red: 0.10, green: 0.11, blue: 0.14)
    }

    var body: some View {
        Text(suit.symbol)
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(ink)
            .shadow(color: ClassicCardFace.paper, radius: 1)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            .padding(.top, 1)
            .padding(.trailing, 4)
    }
}

private struct EmptySlot: View {
    var symbol: String
    var highlighted: Bool

    var body: some View {
        RoundedRectangle(cornerRadius: CardMetrics.corner, style: .continuous)
            .fill(Color.black.opacity(0.16))
            .overlay {
                RoundedRectangle(cornerRadius: CardMetrics.corner, style: .continuous)
                    .strokeBorder(highlighted ? Color.white.opacity(0.95) : Color.white.opacity(0.38), lineWidth: highlighted ? 2.5 : 1.2)
            }
            .overlay {
                Text(symbol)
                    .font(.system(size: symbol.count > 1 ? 18 : 26, weight: .semibold, design: .serif))
                    .foregroundStyle(.white.opacity(0.62))
            }
    }
}

private struct FeltBackground: View {
    var theme: FeltTheme
    var tile: NSImage?
    var scale: TileScale

    var body: some View {
        ZStack {
            RadialGradient(
                colors: [theme.highlight, theme.base],
                center: .center,
                startRadius: 40,
                endRadius: 980
            )
            if let tile {
                switch scale {
                case .tile:
                    Image(nsImage: tile)
                        .resizable(resizingMode: .tile)
                case .stretch:
                    Image(nsImage: tile)
                        .resizable()
                        .scaledToFill()
                case .aspect:
                    Image(nsImage: tile)
                        .resizable()
                        .scaledToFit()
                }
            }
        }
        .ignoresSafeArea()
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

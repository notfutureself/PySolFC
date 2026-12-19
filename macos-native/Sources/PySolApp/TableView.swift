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
            .background { FeltBackground(theme: model.theme) }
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
            Menu {
                ForEach(FeltTheme.allCases) { theme in
                    Button {
                        model.theme = theme
                    } label: {
                        if theme == model.theme {
                            Label(model.feltTitle(theme), systemImage: "checkmark")
                        } else {
                            Text(model.feltTitle(theme))
                        }
                    }
                }
            } label: {
                Label(model.text("toolbar.felt"), systemImage: "paintpalette")
            }
            .help(model.text("toolbar.tableColor"))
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
                .onTapGesture { model.scheduleClick(nil) }
            ForEach(geometry.slots) { slot in
                if piles.indices.contains(slot.pile), piles[slot.pile].cards.isEmpty {
                    EmptySlot(
                        symbol: model.placeholder(for: slot),
                        highlighted: model.isDestination(pile: slot.pile, index: nil) || model.isHinted(pile: slot.pile, index: nil)
                    )
                    .frame(width: slot.rect.width, height: min(slot.rect.height, CardMetrics.height))
                    .position(x: slot.rect.midX, y: slot.rect.minY + CardMetrics.height / 2)
                    .zIndex(slot.z)
                    .onTapGesture(count: 2) { model.doubleClick(.slot(slot)) }
                    .onTapGesture(count: 1) { model.scheduleClick(.slot(slot)) }
                }
            }
            ForEach(geometry.cards) { frame in
                if let card = model.card(at: frame) {
                    let lifted = model.isLifted(frame)
                    CardChrome(
                        card: card,
                        theme: model.theme,
                        language: model.catalogLanguage,
                        selected: model.isSelected(pile: frame.pile, index: frame.index),
                        hinted: model.isHinted(pile: frame.pile, index: frame.index),
                        destination: model.isDestination(pile: frame.pile, index: frame.index),
                        lifted: lifted
                    )
                    .position(x: frame.rect.midX, y: frame.rect.midY)
                    .offset(model.dragOffset(for: frame))
                    .zIndex(lifted ? 1_000 + frame.z : frame.z)
                    .onTapGesture(count: 2) { model.doubleClick(.card(frame)) }
                    .onTapGesture(count: 1) { model.scheduleClick(.card(frame)) }
                    .highPriorityGesture(dragGesture(frame))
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

    private func dragGesture(_ frame: CardFrame) -> some Gesture {
        DragGesture(minimumDistance: 6, coordinateSpace: .named("table"))
            .onChanged { value in
                model.updateDrag(frame: frame, translation: value.translation)
            }
            .onEnded { value in
                model.endDrag(at: value.location)
            }
    }
}

private struct CardChrome: View {
    var card: Card
    var theme: FeltTheme
    var language: CatalogLanguage
    var selected: Bool
    var hinted: Bool
    var destination: Bool
    var lifted: Bool

    var body: some View {
        CardFace(card: card, theme: theme, language: language)
            .overlay {
                RoundedRectangle(cornerRadius: CardMetrics.corner, style: .continuous)
                    .strokeBorder(ring ?? .clear, lineWidth: ring == nil ? 0 : 3)
            }
            .shadow(color: .black.opacity(lifted ? 0.45 : 0.30), radius: lifted ? 16 : 3, y: lifted ? 10 : 2)
            .scaleEffect(lifted ? 1.04 : 1)
            .rotationEffect(.degrees(lifted ? 2 : 0))
    }

    private var ring: Color? {
        if selected { return Color(red: 0.98, green: 0.82, blue: 0.28) }
        if hinted { return Color(red: 0.55, green: 0.88, blue: 1) }
        if destination { return Color.white.opacity(0.95) }
        return nil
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

    var body: some View {
        RadialGradient(
            colors: [theme.highlight, theme.base],
            center: .center,
            startRadius: 40,
            endRadius: 980
        )
        .ignoresSafeArea()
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

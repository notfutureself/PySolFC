import SwiftUI
import PySolEngine

/// The three sidebar pages. Launch stays on the game list. A new game or deal opens the current one.
enum SidebarPage: Hashable {
    case games
    case current
    case settings
}

struct GameBrowser: View {
    @Bindable var model: AppModel
    @FocusState private var searchFocused: Bool
    @FocusState private var dealFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            LiveStats(model: model, titleMarker: "sidebar.gameTitle")
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 8)
            Picker(model.text("sidebar.games"), selection: $model.sidebarPage) {
                Text(model.text("sidebar.games")).tag(SidebarPage.games)
                Text(model.text("sidebar.current")).tag(SidebarPage.current)
                Text(model.text("sidebar.settings")).tag(SidebarPage.settings)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
            .background(FrameMarker(name: "sidebar.tabs"))
            switch model.sidebarPage {
            case .games:
                GamesPage(model: model, searchFocused: $searchFocused)
            case .current:
                CurrentGamePage(model: model, dealFocused: $dealFocused)
            case .settings:
                SettingsPage(model: model)
            }
        }
        .onChange(of: model.searchFocusID) { _, _ in
            Task { @MainActor in searchFocused = true }
        }
        .onChange(of: model.dealFocusID) { _, _ in
            Task { @MainActor in dealFocused = true }
        }
    }
}

/// Game name and the four live stats. The same block is drawn on the table while the sidebar is hidden.
struct LiveStats: View {
    var model: AppModel
    var titleMarker: String
    var movesMarker = "stat.moves"
    var timeMarker = "stat.time"
    var passMarker = "stat.pass"
    var scoreMarker = "stat.score"

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.gameTitle(model.game.metadata))
                .font(.headline)
                .foregroundStyle(Color(nsColor: .labelColor))
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
                .background(FrameMarker(name: titleMarker))
            labeled(model.movesLabel(model.game.state.moveCount), movesMarker)
            labeled(model.timeText, timeMarker)
            labeled(model.passLabel(model.game.state.round), passMarker)
            labeled(model.scoreLabel(model.game.state.score), scoreMarker)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func labeled(_ text: String, _ marker: String) -> some View {
        Text(text)
            .font(.callout.monospacedDigit())
            .foregroundStyle(Color(nsColor: .labelColor))
            .background(FrameMarker(name: marker))
    }
}

/// A zero-cost view the tests use to read a control's frame. It fills its parent.
struct FrameMarker: NSViewRepresentable {
    var name: String

    func makeNSView(context: Context) -> NSView {
        let view = NSView(frame: .zero)
        view.identifier = NSUserInterfaceItemIdentifier(name)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        view.identifier = NSUserInterfaceItemIdentifier(name)
    }
}

private struct GamesPage: View {
    @Bindable var model: AppModel
    var searchFocused: FocusState<Bool>.Binding

    var body: some View {
        VStack(spacing: 0) {
            SidebarCommands(model: model)
            TextField(model.text("browser.search"), text: $model.searchText)
                .textFieldStyle(.roundedBorder)
                .focused(searchFocused)
                .padding(.horizontal, 10)
                .padding(.bottom, 6)
                .background(FrameMarker(name: "sidebar.search"))
            // The list stays in place when the query matches nothing, so the field above can still be cleared.
            List {
                if model.visibleGames.isEmpty {
                    ContentUnavailableView(
                        model.favoritesOnly ? model.text("browser.noFavorites") : model.text("browser.noMatches"),
                        systemImage: model.favoritesOnly ? "star" : "magnifyingglass",
                        description: Text(model.favoritesOnly ? model.text("browser.noFavoritesDetail") : model.text("browser.noMatchesDetail"))
                    )
                    .frame(maxWidth: .infinity, minHeight: 180)
                    .listRowSeparator(.hidden)
                } else {
                    ForEach(model.visibleCategories, id: \.self) { category in
                        Section(model.categoryTitle(category)) {
                            ForEach(model.games(in: category)) { meta in
                                GameRow(model: model, meta: meta)
                            }
                        }
                    }
                }
            }
            .listStyle(.sidebar)
        }
    }
}

/// Surprise Me and Favorites share one width, one alignment, and one control size.
/// Surprise stays the primary action. Favorites is the same button with a star for the on state.
private struct SidebarCommands: View {
    var model: AppModel

    var body: some View {
        VStack(spacing: 8) {
            Button {
                model.surpriseMe()
            } label: {
                Label(model.text("toolbar.surprise"), systemImage: "dice")
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .background(FrameMarker(name: "sidebar.surprise"))
            .disabled(model.isReplaying)
            .help(model.text("toolbar.surpriseHelp"))

            Button {
                model.favoritesOnly.toggle()
            } label: {
                Label(
                    model.text("browser.favorites"),
                    systemImage: model.favoritesOnly ? "star.fill" : "star"
                )
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .frame(maxWidth: .infinity)
            .background(FrameMarker(name: "sidebar.favorites"))
            .accessibilityAddTraits(model.favoritesOnly ? .isSelected : [])
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 6)
    }
}

private struct CurrentGamePage: View {
    @Bindable var model: AppModel
    var dealFocused: FocusState<Bool>.Binding

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                TextCommand(title: model.text("toolbar.newDeal"), marker: "sidebar.newDeal") {
                    model.newDeal()
                }
                TextCommand(title: model.text("toolbar.restartDeal"), marker: "sidebar.restart") {
                    model.restartDeal()
                }
                HStack(spacing: 6) {
                    Text(model.text("toolbar.deal"))
                        .foregroundStyle(Color(nsColor: .labelColor))
                        .lineLimit(1)
                        .layoutPriority(1)
                    TextField(model.text("toolbar.deal"), text: $model.dealField)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 64)
                        .focused(dealFocused)
                        .onSubmit { model.commitDealField() }
                    DealStepButton(
                        title: "◀",
                        help: model.text("deal.previous"),
                        enabled: model.canStepToPreviousDeal,
                        marker: "sidebar.dealPrevious"
                    ) {
                        model.stepDeal(by: -1)
                    }
                    DealStepButton(
                        title: "▶",
                        help: model.text("deal.next"),
                        enabled: model.canStepToNextDeal,
                        marker: "sidebar.dealNext"
                    ) {
                        model.stepDeal(by: 1)
                    }
                }
                .background(FrameMarker(name: "sidebar.deal"))
                TextCommand(
                    title: model.backHelp(),
                    enabled: model.canReturnToPreviousGame,
                    marker: "sidebar.back"
                ) {
                    model.returnToPreviousGame()
                }
                TextCommand(title: model.text("toolbar.undo"), enabled: model.canUndo, marker: "sidebar.undo") {
                    model.undo()
                }
                TextCommand(title: model.text("toolbar.redo"), enabled: model.canRedo, marker: "sidebar.redo") {
                    model.redo()
                }
                TextCommand(
                    title: model.text("toolbar.hint"),
                    enabled: !model.isReplaying && !model.game.state.won,
                    marker: "sidebar.hint"
                ) {
                    model.showHint()
                }
                TextCommand(
                    title: model.text("toolbar.autoComplete"),
                    enabled: !model.isReplaying && !model.game.state.won,
                    marker: "sidebar.autoComplete"
                ) {
                    model.autoComplete()
                }
                TextCommand(
                    title: model.text("menu.dealFromStock"),
                    enabled: model.canDealStock,
                    marker: "sidebar.dealStock"
                ) {
                    model.dealStock()
                }
                TextCommand(title: model.text("toolbar.rules"), marker: "sidebar.rules") {
                    model.presentRules()
                }
                TextCommand(title: model.text("toolbar.statistics"), marker: "sidebar.statistics") {
                    model.showStats = true
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
        }
    }
}

private struct SettingsPage: View {
    var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                LanguagePicker(model: model)
                CardsetPicker(model: model)
                TablePicker(model: model)
                SoundPicker(model: model)
                HintModePicker(model: model)
                MotionPicker(model: model)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Previous and next deal. The chevron is the control's own title, black when it can be used and gray when it cannot.
private struct DealStepButton: View {
    var title: String
    var help: String
    var enabled: Bool
    var marker: String
    var action: @MainActor () -> Void

    var body: some View {
        DealStepControl(title: title, help: help, enabled: enabled, marker: marker, action: action)
            .frame(width: 28, height: 24)
            .disabled(!enabled)
            .help(help)
    }
}

private struct DealStepControl: NSViewRepresentable {
    var title: String
    var help: String
    var enabled: Bool
    var marker: String
    var action: @MainActor () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(action: action)
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton()
        button.target = context.coordinator
        button.action = #selector(Coordinator.press(_:))
        button.bezelStyle = .rounded
        button.setButtonType(.momentaryPushIn)
        button.controlSize = .small
        button.alignment = .center
        button.font = .systemFont(ofSize: 13, weight: .semibold)
        context.coordinator.apply(title: title, help: help, enabled: enabled, marker: marker, to: button)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
        context.coordinator.apply(title: title, help: help, enabled: enabled, marker: marker, to: button)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSButton, context: Context) -> CGSize? {
        CGSize(width: 28, height: 24)
    }

    @MainActor
    final class Coordinator: NSObject {
        var action: @MainActor () -> Void

        init(action: @escaping @MainActor () -> Void) {
            self.action = action
        }

        @objc func press(_ sender: NSButton) {
            MainActor.assumeIsolated {
                action()
            }
        }

        func apply(title: String, help: String, enabled: Bool, marker: String, to button: NSButton) {
            button.identifier = NSUserInterfaceItemIdentifier(marker)
            button.isEnabled = enabled
            button.toolTip = help
            button.setAccessibilityLabel(help)
            let color: NSColor = enabled ? .labelColor : .disabledControlTextColor
            let style = NSMutableParagraphStyle()
            style.alignment = .center
            button.attributedTitle = NSAttributedString(
                string: title,
                attributes: [
                    .foregroundColor: color,
                    .font: NSFont.systemFont(ofSize: 13, weight: .semibold),
                    .paragraphStyle: style
                ]
            )
            button.contentTintColor = color
        }
    }
}

/// Enabled actions use the label color, which is black on a light sidebar.
/// Gray is reserved for a control that cannot be used right now.
/// An AppKit button so the title and its ink are the control itself, not a SwiftUI overlay.
private struct TextCommand: View {
    var title: String
    var enabled: Bool = true
    var marker: String?
    var action: @MainActor () -> Void

    var body: some View {
        CommandButton(title: title, enabled: enabled, marker: marker, action: action)
            .disabled(!enabled)
    }
}

private struct CommandButton: NSViewRepresentable {
    var title: String
    var enabled: Bool = true
    var marker: String?
    var action: @MainActor () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(action: action)
    }

    func makeNSView(context: Context) -> NSButton {
        let button = NSButton()
        button.target = context.coordinator
        button.action = #selector(Coordinator.press(_:))
        button.bezelStyle = .rounded
        button.setButtonType(.momentaryPushIn)
        button.alignment = .left
        button.lineBreakMode = .byWordWrapping
        button.font = .systemFont(ofSize: NSFont.systemFontSize)
        button.setContentHuggingPriority(.defaultLow, for: .horizontal)
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        (button.cell as? NSButtonCell)?.wraps = true
        context.coordinator.apply(title: title, enabled: enabled, marker: marker, to: button)
        return button
    }

    func updateNSView(_ button: NSButton, context: Context) {
        context.coordinator.action = action
        context.coordinator.apply(title: title, enabled: enabled, marker: marker, to: button)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSButton, context: Context) -> CGSize? {
        let width = proposal.width ?? nsView.intrinsicContentSize.width
        let fitting = nsView.sizeThatFits(NSSize(width: max(width, 40), height: 80))
        return CGSize(width: width, height: max(28, fitting.height))
    }

    @MainActor
    final class Coordinator: NSObject {
        var action: @MainActor () -> Void

        init(action: @escaping @MainActor () -> Void) {
            self.action = action
        }

        @objc func press(_ sender: NSButton) {
            MainActor.assumeIsolated {
                action()
            }
        }

        func apply(title: String, enabled: Bool, marker: String?, to button: NSButton) {
            if let marker {
                button.identifier = NSUserInterfaceItemIdentifier(marker)
            }
            button.isEnabled = enabled
            let color: NSColor = enabled ? .labelColor : .disabledControlTextColor
            let style = NSMutableParagraphStyle()
            style.alignment = .left
            style.lineBreakMode = .byWordWrapping
            button.attributedTitle = NSAttributedString(
                string: title,
                attributes: [
                    .foregroundColor: color,
                    .font: NSFont.systemFont(ofSize: NSFont.systemFontSize),
                    .paragraphStyle: style
                ]
            )
            button.contentTintColor = color
            button.toolTip = title
        }
    }
}

private struct GameRow: View {
    var model: AppModel
    var meta: GameMetadata

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.gameTitle(meta))
                    .foregroundStyle(.primary)
                Text(model.difficultyTitle(meta.difficulty))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Button {
                model.toggleFavorite(meta.id)
            } label: {
                Image(systemName: model.profile.isFavorite(meta.id) ? "star.fill" : "star")
                    .foregroundStyle(model.profile.isFavorite(meta.id) ? Color.yellow : Color.secondary)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(model.profile.isFavorite(meta.id) ? model.text("favorite.remove") : model.text("favorite.add"))
            .help(model.profile.isFavorite(meta.id) ? model.text("favorite.remove") : model.text("favorite.add"))
        }
        .contentShape(Rectangle())
        .padding(.vertical, 2)
        .listRowBackground(
            meta.id == model.game.metadata.id
                ? Color.accentColor.opacity(0.22)
                : Color.clear
        )
        .onTapGesture { model.selectGame(meta.id) }
        .contextMenu {
            Button(model.text("menu.play")) { model.selectGame(meta.id) }
            Button(model.text("menu.rules")) { model.presentRules(for: meta.id) }
            Button(model.profile.isFavorite(meta.id) ? model.text("menu.removeFavorite") : model.text("menu.addFavorite")) {
                model.toggleFavorite(meta.id)
            }
        }
    }
}

struct RulesPopover: View {
    var model: AppModel
    var meta: GameMetadata

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(model.gameTitle(meta))
                .font(.title3.weight(.semibold))
            Text("\(model.categoryTitle(meta.category)) · \(model.difficultyTitle(meta.difficulty))")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(model.rulesText(meta))
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            Text(model.text("rules.sameDeal"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .frame(width: 340)
    }
}

struct StatsSheet: View {
    @Bindable var model: AppModel

    private var rows: [StatRow] {
        GameCatalog.allMetadata.map { meta in
            let stats = model.profile.stats(for: meta.id)
            return StatRow(
                id: meta.id,
                name: model.gameTitle(meta),
                played: stats.played,
                won: stats.won,
                rate: stats.played == 0 ? "—" : String(format: "%.0f%%", stats.winRate * 100),
                bestTime: stats.bestTimeSeconds.map(ClockFormat.string(seconds:)) ?? "—",
                fewest: stats.fewestMoves.map(String.init) ?? "—",
                streak: "\(stats.currentStreak)",
                bestStreak: "\(stats.bestStreak)"
            )
        }
    }

    var body: some View {
        NavigationStack {
            Table(rows) {
                TableColumn(model.text("stats.game"), value: \.name)
                TableColumn(model.text("stats.played")) { row in Text("\(row.played)") }
                TableColumn(model.text("stats.won")) { row in Text("\(row.won)") }
                TableColumn(model.text("stats.winRate"), value: \.rate)
                TableColumn(model.text("stats.bestTime"), value: \.bestTime)
                TableColumn(model.text("stats.fewestMoves"), value: \.fewest)
                TableColumn(model.text("stats.streak"), value: \.streak)
                TableColumn(model.text("stats.bestStreak"), value: \.bestStreak)
            }
            .navigationTitle(model.text("stats.title"))
            .toolbar {
                Button(model.text("stats.done")) { model.showStats = false }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .frame(minWidth: 760, minHeight: 420)
    }
}

private struct StatRow: Identifiable {
    var id: String
    var name: String
    var played: Int
    var won: Int
    var rate: String
    var bestTime: String
    var fewest: String
    var streak: String
    var bestStreak: String
}

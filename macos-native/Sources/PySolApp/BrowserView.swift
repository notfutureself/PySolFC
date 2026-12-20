import SwiftUI
import PySolEngine

struct GameBrowser: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            SidebarCommands(model: model)
            // The sidebar search field is hosted by this list. Replacing the list with the
            // empty state removes the field and leaves the typed query with no way to clear it.
            List {
                if model.visibleGames.isEmpty {
                    ContentUnavailableView(
                        model.favoritesOnly ? model.text("browser.noFavorites") : model.text("browser.noMatches"),
                        systemImage: model.favoritesOnly ? "star" : "magnifyingglass",
                        description: Text(model.favoritesOnly ? model.text("browser.noFavoritesDetail") : model.text("browser.noMatchesDetail"))
                    )
                    .frame(maxWidth: .infinity, minHeight: 220)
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
        .navigationTitle(model.text("app.title"))
        .searchable(text: $model.searchText, placement: .sidebar, prompt: model.text("browser.search"))
    }
}

/// A zero-cost view the tests use to read a control's frame. It fills its parent.
private struct FrameMarker: NSViewRepresentable {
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
        .padding(.top, 10)
        .padding(.bottom, 6)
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

import SwiftUI
import PySolEngine

struct GameBrowser: View {
    @Bindable var model: AppModel

    var body: some View {
        VStack(spacing: 0) {
            Toggle(isOn: $model.favoritesOnly) {
                Label("Favorites", systemImage: model.favoritesOnly ? "star.fill" : "star")
            }
            .toggleStyle(.button)
            .padding(10)
            if model.visibleGames.isEmpty {
                ContentUnavailableView(
                    model.favoritesOnly ? "No favorites" : "No matches",
                    systemImage: model.favoritesOnly ? "star" : "magnifyingglass",
                    description: Text(model.favoritesOnly ? "Star a game to keep it here." : "Try another name.")
                )
            } else {
                List {
                    ForEach(model.visibleCategories, id: \.self) { category in
                        Section(category) {
                            ForEach(model.games(in: category)) { meta in
                                GameRow(model: model, meta: meta)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
        }
        .navigationTitle("PySol Native")
        .searchable(text: $model.searchText, placement: .sidebar, prompt: "Search games")
    }
}

private struct GameRow: View {
    var model: AppModel
    var meta: GameMetadata

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(meta.name)
                    .foregroundStyle(.primary)
                Text(meta.difficulty.label)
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
            .help(model.profile.isFavorite(meta.id) ? "Remove favorite" : "Add favorite")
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
            Button("Play") { model.selectGame(meta.id) }
            Button("Rules") { model.presentRules(for: meta.id) }
            Button(model.profile.isFavorite(meta.id) ? "Remove Favorite" : "Add Favorite") {
                model.toggleFavorite(meta.id)
            }
        }
    }
}

struct RulesPopover: View {
    var meta: GameMetadata

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(meta.name)
                .font(.title3.weight(.semibold))
            Text("\(meta.category) · \(meta.difficulty.label)")
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(meta.rulesSummary)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            Text("A deal number always deals the same cards in this app.")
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
                name: meta.name,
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
                TableColumn("Game", value: \.name)
                TableColumn("Played") { row in Text("\(row.played)") }
                TableColumn("Won") { row in Text("\(row.won)") }
                TableColumn("Win rate", value: \.rate)
                TableColumn("Best time", value: \.bestTime)
                TableColumn("Fewest moves", value: \.fewest)
                TableColumn("Streak", value: \.streak)
                TableColumn("Best streak", value: \.bestStreak)
            }
            .navigationTitle("Statistics")
            .toolbar {
                Button("Done") { model.showStats = false }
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

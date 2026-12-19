import Foundation

/// Statistics, favorites, the deal number last chosen for each game, the interface language,
/// and the optional cardset, table, and sound choices.
public struct PlayerProfile: Codable, Equatable, Sendable {
    public var stats: [String: GameStats]
    public var favorites: [String]
    public var dealNumbers: [String: Int]
    public var language: AppLanguage
    /// `builtin` keeps the canvas cards. `classic` selects the bundled Classic deck.
    /// Any other value is a discovered cardset directory name.
    public var cardsetID: String
    /// `felt.<name>` selects a built-in felt. `tile.<relative path>` selects a file under `data/tiles`.
    public var tableID: String
    public var soundEnabled: Bool

    public init(
        stats: [String: GameStats] = [:],
        favorites: [String] = [],
        dealNumbers: [String: Int] = [:],
        language: AppLanguage = .system,
        cardsetID: String = AppearanceID.builtinCardset,
        tableID: String = AppearanceID.defaultTable,
        soundEnabled: Bool = true
    ) {
        self.stats = stats
        self.favorites = favorites
        self.dealNumbers = dealNumbers
        self.language = language
        self.cardsetID = cardsetID
        self.tableID = tableID
        self.soundEnabled = soundEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case stats
        case favorites
        case dealNumbers
        case language
        case cardsetID
        case tableID
        case soundEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stats = try container.decodeIfPresent([String: GameStats].self, forKey: .stats) ?? [:]
        favorites = try container.decodeIfPresent([String].self, forKey: .favorites) ?? []
        dealNumbers = try container.decodeIfPresent([String: Int].self, forKey: .dealNumbers) ?? [:]
        language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        cardsetID = try container.decodeIfPresent(String.self, forKey: .cardsetID) ?? AppearanceID.builtinCardset
        tableID = try container.decodeIfPresent(String.self, forKey: .tableID) ?? AppearanceID.defaultTable
        soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(stats, forKey: .stats)
        try container.encode(favorites, forKey: .favorites)
        try container.encode(dealNumbers, forKey: .dealNumbers)
        try container.encode(language, forKey: .language)
        try container.encode(cardsetID, forKey: .cardsetID)
        try container.encode(tableID, forKey: .tableID)
        try container.encode(soundEnabled, forKey: .soundEnabled)
    }

    public func isFavorite(_ gameID: String) -> Bool {
        favorites.contains(gameID)
    }

    /// Appends a new favorite. Toggling an existing favorite removes it and keeps the rest in order.
    public mutating func toggleFavorite(_ gameID: String) {
        if let index = favorites.firstIndex(of: gameID) {
            favorites.remove(at: index)
        } else {
            favorites.append(gameID)
        }
    }

    public func dealNumber(for gameID: String) -> Int {
        dealNumbers[gameID] ?? 1
    }

    public mutating func noteDeal(_ number: Int, for gameID: String) {
        dealNumbers[gameID] = max(0, number)
    }

    public mutating func noteResult(gameID: String, won: Bool, moves: Int, seconds: Double) {
        var record = stats[gameID] ?? GameStats()
        if won {
            record.recordWin(moves: moves, seconds: seconds)
        } else {
            record.recordLoss()
        }
        stats[gameID] = record
    }

    public func stats(for gameID: String) -> GameStats {
        stats[gameID] ?? GameStats()
    }
}

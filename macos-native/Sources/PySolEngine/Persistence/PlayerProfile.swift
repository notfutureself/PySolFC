import Foundation

/// Statistics, favorites, and the deal number last chosen for each game.
public struct PlayerProfile: Codable, Equatable, Sendable {
    public var stats: [String: GameStats]
    public var favorites: [String]
    public var dealNumbers: [String: Int]

    public init(
        stats: [String: GameStats] = [:],
        favorites: [String] = [],
        dealNumbers: [String: Int] = [:]
    ) {
        self.stats = stats
        self.favorites = favorites
        self.dealNumbers = dealNumbers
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

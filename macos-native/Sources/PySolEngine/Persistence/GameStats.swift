import Foundation

/// Per-game record. A finished win updates the bests. A loss clears only the current streak.
public struct GameStats: Codable, Equatable, Sendable {
    public var played: Int
    public var won: Int
    public var bestTimeSeconds: Double?
    public var fewestMoves: Int?
    public var currentStreak: Int
    public var bestStreak: Int

    public init(
        played: Int = 0,
        won: Int = 0,
        bestTimeSeconds: Double? = nil,
        fewestMoves: Int? = nil,
        currentStreak: Int = 0,
        bestStreak: Int = 0
    ) {
        self.played = played
        self.won = won
        self.bestTimeSeconds = bestTimeSeconds
        self.fewestMoves = fewestMoves
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
    }

    public var winRate: Double {
        guard played > 0 else { return 0 }
        return Double(won) / Double(played)
    }

    public mutating func recordWin(moves: Int, seconds: Double) {
        played += 1
        won += 1
        currentStreak += 1
        bestStreak = max(bestStreak, currentStreak)
        if let bestTimeSeconds {
            self.bestTimeSeconds = min(bestTimeSeconds, seconds)
        } else {
            bestTimeSeconds = seconds
        }
        if let fewestMoves {
            self.fewestMoves = min(fewestMoves, moves)
        } else {
            fewestMoves = moves
        }
    }

    public mutating func recordLoss() {
        played += 1
        currentStreak = 0
    }
}

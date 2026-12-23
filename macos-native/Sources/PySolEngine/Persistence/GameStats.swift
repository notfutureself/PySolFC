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
        self.bestTimeSeconds = bestTimeSeconds.flatMap { SavedSession.isValidDuration($0) ? $0 : nil }
        self.fewestMoves = fewestMoves
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let played = try container.decode(Int.self, forKey: .played)
        let won = try container.decode(Int.self, forKey: .won)
        let rawBestTime = try container.decodeIfPresent(Double.self, forKey: .bestTimeSeconds)
        let fewestMoves = try container.decodeIfPresent(Int.self, forKey: .fewestMoves)
        let currentStreak = try container.decode(Int.self, forKey: .currentStreak)
        let bestStreak = try container.decode(Int.self, forKey: .bestStreak)
        self.init(
            played: played,
            won: won,
            bestTimeSeconds: rawBestTime,
            fewestMoves: fewestMoves,
            currentStreak: currentStreak,
            bestStreak: bestStreak
        )
    }

    public var winRate: Double {
        guard played > 0 else { return 0 }
        return Double(won) / Double(played)
    }

    public mutating func recordWin(moves: Int, seconds: Double) {
        played = DealNumberLimits.incremented(played)
        won = DealNumberLimits.incremented(won)
        currentStreak = DealNumberLimits.incremented(currentStreak)
        bestStreak = max(bestStreak, currentStreak)
        if SavedSession.isValidDuration(seconds) {
            if let bestTimeSeconds {
                self.bestTimeSeconds = min(bestTimeSeconds, seconds)
            } else {
                bestTimeSeconds = seconds
            }
        }
        if let fewestMoves {
            self.fewestMoves = min(fewestMoves, moves)
        } else {
            fewestMoves = moves
        }
    }

    public mutating func recordLoss() {
        played = DealNumberLimits.incremented(played)
        currentStreak = 0
    }
}

import Foundation

/// One in-progress deal. `elapsedSeconds` is a duration, not a clock time.
public struct SavedSession: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var gameID: String
    public var state: GameState
    public var history: UndoRedoStack<Move>
    public var nextMoveID: Int
    public var elapsedSeconds: Double
    public var resultRecorded: Bool

    public init(
        version: Int = SavedSession.currentVersion,
        gameID: String,
        state: GameState,
        history: UndoRedoStack<Move>,
        nextMoveID: Int,
        elapsedSeconds: Double,
        resultRecorded: Bool
    ) {
        self.version = version
        self.gameID = gameID
        self.state = state
        self.history = history
        self.nextMoveID = nextMoveID
        self.elapsedSeconds = elapsedSeconds
        self.resultRecorded = resultRecorded
    }

    public init(game: PlayableGame, elapsedSeconds: Double, resultRecorded: Bool = false) {
        self.init(
            gameID: game.metadata.id,
            state: game.state,
            history: game.history,
            nextMoveID: game.nextMoveID,
            elapsedSeconds: elapsedSeconds,
            resultRecorded: resultRecorded
        )
    }

    /// Copies the saved position onto a game of the same id. History is included, so undo still works.
    @discardableResult
    public func apply(to game: inout PlayableGame) -> Bool {
        guard game.metadata.id == gameID else { return false }
        game.state = state
        game.history = history
        game.nextMoveID = nextMoveID
        return true
    }
}

/// Counts a finished deal once. Browsing a deal with no moves is not a played game.
public enum SessionBookkeeping {
    public static func recordIfNeeded(
        profile: inout PlayerProfile,
        session: inout SavedSession,
        won: Bool
    ) {
        guard !session.resultRecorded else { return }
        let finished = won || session.state.moveCount > 0
        guard finished else { return }
        profile.noteResult(
            gameID: session.gameID,
            won: won,
            moves: session.state.moveCount,
            seconds: session.elapsedSeconds
        )
        profile.noteDeal(session.state.dealNumber, for: session.gameID)
        session.resultRecorded = true
    }
}

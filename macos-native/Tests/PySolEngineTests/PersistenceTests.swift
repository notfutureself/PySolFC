import Foundation
import Testing
@testable import PySolEngine

@Test func statsTrackBestsStreaksAndWinRate() {
    var stats = GameStats()
    stats.recordWin(moves: 100, seconds: 200)
    #expect(stats.played == 1)
    #expect(stats.won == 1)
    #expect(stats.currentStreak == 1)
    #expect(stats.bestStreak == 1)
    #expect(stats.fewestMoves == 100)
    #expect(stats.bestTimeSeconds == 200)

    stats.recordWin(moves: 140, seconds: 260)
    #expect(stats.currentStreak == 2)
    #expect(stats.fewestMoves == 100)
    #expect(stats.bestTimeSeconds == 200)

    stats.recordWin(moves: 80, seconds: 90)
    #expect(stats.fewestMoves == 80)
    #expect(stats.bestTimeSeconds == 90)
    #expect(stats.bestStreak == 3)

    stats.recordLoss()
    #expect(stats.played == 4)
    #expect(stats.won == 3)
    #expect(stats.currentStreak == 0)
    #expect(stats.bestStreak == 3)
    #expect(stats.winRate == 0.75)
}

@Test func favoritesKeepOrderAndDealNumbersRoundTrip() {
    var profile = PlayerProfile()
    profile.toggleFavorite("golf")
    profile.toggleFavorite("klondike")
    profile.toggleFavorite("freecell")
    profile.toggleFavorite("klondike")
    #expect(profile.favorites == ["golf", "freecell"])
    #expect(profile.isFavorite("golf"))
    #expect(!profile.isFavorite("klondike"))

    profile.noteDeal(42, for: "freecell")
    #expect(profile.dealNumber(for: "freecell") == 42)
    #expect(profile.dealNumber(for: "spider-4") == 1)
    let game = GameCatalog.make(id: "freecell", dealNumber: profile.dealNumber(for: "freecell"))
    #expect(game?.state.dealNumber == 42)
    #expect(game?.state.seed == 42)
}

@Test func bookkeepingCountsAFinishedDealOnce() {
    var profile = PlayerProfile()
    var session = SavedSession(
        gameID: "klondike",
        state: GameState(piles: [], moveCount: 3, dealNumber: 9),
        history: UndoRedoStack(),
        nextMoveID: 4,
        elapsedSeconds: 40,
        resultRecorded: false
    )
    SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: true)
    #expect(session.resultRecorded)
    #expect(profile.stats(for: "klondike").played == 1)
    #expect(profile.stats(for: "klondike").won == 1)
    #expect(profile.dealNumber(for: "klondike") == 9)

    SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: true)
    #expect(profile.stats(for: "klondike").played == 1)

    var browsing = SavedSession(
        gameID: "golf",
        state: GameState(piles: [], moveCount: 0),
        history: UndoRedoStack(),
        nextMoveID: 1,
        elapsedSeconds: 5,
        resultRecorded: false
    )
    SessionBookkeeping.recordIfNeeded(profile: &profile, session: &browsing, won: false)
    #expect(!browsing.resultRecorded)
    #expect(profile.stats["golf"] == nil)

    browsing.state.moveCount = 2
    SessionBookkeeping.recordIfNeeded(profile: &profile, session: &browsing, won: false)
    #expect(browsing.resultRecorded)
    #expect(profile.stats(for: "golf").played == 1)
    #expect(profile.stats(for: "golf").won == 0)
    #expect(profile.stats(for: "golf").currentStreak == 0)
}

@Test func savedSessionRestoresUndoThroughJSON() throws {
    var game = GameCatalog.make(id: "klondike", dealNumber: 4)!
    let opening = game.state
    let dealt = game.apply(Move(action: .stockDeal, label: "Deal"))
    #expect(dealt)
    #expect(game.state.moveCount == 1)
    let played = game.state

    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-native-tests-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let store = GameStore(directory: directory)

    var session = SavedSession(game: game, elapsedSeconds: 12.5, resultRecorded: false)
    try store.saveSession(session)
    let raw = try String(contentsOf: directory.appendingPathComponent(GameStore.sessionFileName), encoding: .utf8)
    #expect(raw.contains("\n"))
    #expect(raw.contains("\"gameID\""))

    let loaded = try store.loadSession()
    #expect(loaded == session)

    var fresh = GameCatalog.make(id: "klondike", dealNumber: 1)!
    #expect(loaded?.apply(to: &fresh) == true)
    let undone = fresh.undo()
    #expect(undone)
    #expect(fresh.state.piles == opening.piles)
    #expect(fresh.state.moveCount == 0)
    #expect(fresh.state.seed == opening.seed)
    #expect(fresh.state.dealNumber == opening.dealNumber)
    let redone = fresh.redo()
    #expect(redone)
    #expect(fresh.state.piles == played.piles)
    #expect(fresh.state.moveCount == 1)

    var profile = PlayerProfile()
    profile.toggleFavorite("pyramid")
    profile.noteDeal(15, for: "pyramid")
    profile.noteResult(gameID: "pyramid", won: true, moves: 60, seconds: 300)
    try store.saveProfile(profile)
    #expect(try store.loadProfile() == profile)

    try store.clearSession()
    #expect(try store.loadSession() == nil)

    session.version = 99
    try store.saveSession(session)
    var rejected = false
    do {
        _ = try store.loadSession()
    } catch let error as GameStoreError {
        rejected = error == .unsupportedVersion(99)
    }
    #expect(rejected)
    #expect(GameStore.applicationSupportDirectory().lastPathComponent == GameStore.folderName)

    session.version = SavedSession.currentVersion
    try store.savePreviousSession(session)
    #expect(try store.loadPreviousSession() == session)
    try store.clearPreviousSession()
    #expect(try store.loadPreviousSession() == nil)

    session.version = 99
    try store.savePreviousSession(session)
    var previousRejected = false
    do {
        _ = try store.loadPreviousSession()
    } catch let error as GameStoreError {
        previousRejected = error == .unsupportedVersion(99)
    }
    #expect(previousRejected)
}

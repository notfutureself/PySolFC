import Foundation
import Testing
import PySolEngine
@testable import PySolApp

@MainActor
@Test func casinoIsTheDefaultSoundSetAndClassicPlaysTheOriginalClips() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-sound-set-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let model = AppModel(storeDirectory: directory)
    #expect(model.profile.soundSet == .casino)
    #expect(PlayerProfile().soundSet == .casino)
    #expect(model.playbackURL(for: "move")?.path.contains("CasinoSounds") == true)
    #expect(model.playbackURL(for: "drop")?.lastPathComponent.hasPrefix("card-place") == true)
    #expect(model.playbackURL(for: "gamewon")?.lastPathComponent == "gamewon.wav")

    model.setSoundSet(.classic)
    #expect(model.profile.soundSet == .classic)
    #expect(model.playbackURL(for: "move")?.lastPathComponent == "move.wav")
    #expect(model.playbackURL(for: "drop")?.lastPathComponent == "drop.wav")
    #expect(model.playbackURL(for: "dealwaste")?.lastPathComponent == "dealwaste.wav")
    #expect(model.playbackURL(for: "undo")?.lastPathComponent == "undo.wav")
    #expect(model.playbackURL(for: "gamewon")?.lastPathComponent == "gamewon.wav")
    #expect(model.playbackURL(for: "move")?.path.contains("CasinoSounds") == false)

    model.setSoundEnabled(false)
    #expect(model.profile.soundEnabled == false)
    model.setSoundSet(.casino)
    #expect(model.profile.soundEnabled == false)
    #expect(model.playbackURL(for: "move")?.path.contains("CasinoSounds") == true)
    #expect(model.playbackURL(for: "gamewon")?.lastPathComponent == "gamewon.wav")
}

@MainActor
@Test func theSoundSetChoiceIsRememberedBetweenLaunches() throws {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("PySolNative-sound-set-remember-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: directory) }
    let first = AppModel(storeDirectory: directory)
    #expect(first.profile.soundSet == .casino)
    first.setSoundSet(.classic)
    first.setSoundEnabled(false)
    #expect(try GameStore(directory: directory).loadProfile().soundSet == .classic)
    #expect(try GameStore(directory: directory).loadProfile().soundEnabled == false)

    let again = AppModel(storeDirectory: directory)
    #expect(again.profile.soundSet == .classic)
    #expect(again.profile.soundEnabled == false)
    #expect(again.playbackURL(for: "move")?.lastPathComponent == "move.wav")
    #expect(again.playbackURL(for: "gamewon")?.lastPathComponent == "gamewon.wav")

    again.setSoundSet(.casino)
    let casinoAgain = AppModel(storeDirectory: directory)
    #expect(casinoAgain.profile.soundSet == .casino)
    #expect(casinoAgain.playbackURL(for: "move")?.path.contains("CasinoSounds") == true)
    #expect(casinoAgain.playbackURL(for: "gamewon")?.lastPathComponent == "gamewon.wav")
}

@MainActor
@Test func classicSoundSetLeavesTheWinClipOnTheOriginalBank() throws {
    let directory = try #require(CasinoSounds.locate())
    let board = SoundBoard()
    let start = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let library = AssetLibrary.discover(roots: AssetLibrary.searchRoots(start: start))
    board.use(library.sounds)
    board.useCasino(directory)
    board.usesCasino = false
    #expect(board.url(for: "move")?.lastPathComponent == "move.wav")
    #expect(board.url(for: "gamewon")?.lastPathComponent == "gamewon.wav")
    board.usesCasino = true
    #expect(board.url(for: "move")?.path.contains("CasinoSounds") == true)
    #expect(board.url(for: "gamewon")?.lastPathComponent == "gamewon.wav")
    #expect(CasinoSounds.variations(in: directory)["gamewon"] == nil)
}

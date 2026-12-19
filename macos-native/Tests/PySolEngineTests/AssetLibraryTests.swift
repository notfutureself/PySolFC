import Foundation
import Testing
@testable import PySolEngine

@Test func olderProfilesKeepCanvasCardsClassicFeltAndSound() throws {
    let older = #"{"stats":{},"favorites":["golf"],"dealNumbers":{"golf":4}}"#
    let profile = try JSONDecoder().decode(PlayerProfile.self, from: Data(older.utf8))
    #expect(profile.cardsetID == AppearanceID.builtinCardset)
    #expect(profile.tableID == AppearanceID.defaultTable)
    #expect(profile.soundEnabled)
    #expect(profile.language == .system)

    var chosen = profile
    chosen.cardsetID = "neo"
    chosen.tableID = AppearanceID.tile("Baize.png")
    chosen.soundEnabled = false
    let data = try JSONEncoder().encode(chosen)
    let again = try JSONDecoder().decode(PlayerProfile.self, from: data)
    #expect(again == chosen)
    let text = String(decoding: data, as: UTF8.self)
    #expect(text.contains("\"cardsetID\""))
    #expect(text.contains("tile.Baize.png"))
    #expect(text.contains("\"soundEnabled\":false"))
}

@Test func frenchCardsetFacesUsePySolFileNames() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-cardsets-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let sample = root.appendingPathComponent("cardsets/sample", isDirectory: true)
    let hanafuda = root.appendingPathComponent("cardsets/hanafuda", isDirectory: true)
    let incomplete = root.appendingPathComponent("cardsets/missing-face", isDirectory: true)
    let classic = root.appendingPathComponent("data/cardsets/classic-gif", isDirectory: true)
    try FileManager.default.createDirectory(at: sample, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: hanafuda, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: incomplete, withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: classic, withIntermediateDirectories: true)

    try writeCardset(
        sample,
        config: """
        PySolFC cardset;7;.png;1;52;0
        sample; Sample Cards
        71 96
        1
        back01.png
        back01.png;back02.png
        """
    )
    FileManager.default.createFile(atPath: sample.appendingPathComponent("01c.png").path, contents: Data([0x89]))

    try writeCardset(
        hanafuda,
        config: """
        PySolFC cardset;7;.png;2;48;0
        hana; Hanafuda
        71 96
        0
        back.png
        back.png
        """
    )
    FileManager.default.createFile(atPath: hanafuda.appendingPathComponent("01c.png").path, contents: Data([0x89]))

    try writeCardset(
        incomplete,
        config: """
        PySolFC cardset;7;.png;1;52;0
        missing; Missing Face
        71 96
        0
        back.png
        back.png
        """
    )

    let longName = String(repeating: "N", count: 60)
    try writeCardset(
        classic,
        config: """
        PySol cardset;1
        old;\(longName)
        71 96
        0
        back.gif
        back.gif
        """
    )
    FileManager.default.createFile(atPath: classic.appendingPathComponent("01c.gif").path, contents: Data([0x47]))

    let library = AssetLibrary.discover(roots: [root])
    #expect(library.cardsets.map(\.id) == ["classic-gif", "sample"])
    let cardset = try #require(library.cardset(id: "sample"))
    #expect(cardset.name == "Sample Cards")
    #expect(cardset.fileExtension == ".png")
    #expect(cardset.faceURL(rank: .ace, suit: .clubs).lastPathComponent == "01c.png")
    #expect(cardset.faceURL(rank: .king, suit: .spades).lastPathComponent == "13s.png")
    #expect(cardset.faceURL(rank: .ace, suit: .hearts).lastPathComponent == "01h.png")
    #expect(cardset.faceURL(rank: .ten, suit: .diamonds).lastPathComponent == "10d.png")
    #expect(cardset.backURL.lastPathComponent == "back01.png")
    #expect(library.cardset(id: AppearanceID.builtinCardset) == nil)
    #expect(library.cardset(id: "hanafuda") == nil)
    #expect(library.cardset(id: "missing-face") == nil)

    let gif = try #require(library.cardset(id: "classic-gif"))
    #expect(gif.fileExtension == ".gif")
    #expect(gif.name.count == 50)
    #expect(gif.faceURL(rank: .ace, suit: .clubs).lastPathComponent == "01c.gif")
}

@Test func tilesAndSoundsFollowTheDataTree() throws {
    let root = FileManager.default.temporaryDirectory
        .appendingPathComponent("pysol-tiles-\(UUID().uuidString)", isDirectory: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let tiles = root.appendingPathComponent("data/tiles", isDirectory: true)
    let sounds = root.appendingPathComponent("data/sound", isDirectory: true)
    try FileManager.default.createDirectory(at: tiles.appendingPathComponent("stretch", isDirectory: true), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: tiles.appendingPathComponent("save-aspect", isDirectory: true), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: tiles.appendingPathComponent("save-aspect-4k", isDirectory: true), withIntermediateDirectories: true)
    try FileManager.default.createDirectory(at: sounds, withIntermediateDirectories: true)
    FileManager.default.createFile(atPath: tiles.appendingPathComponent("Baize.png").path, contents: Data([0x89]))
    FileManager.default.createFile(atPath: tiles.appendingPathComponent("stretch/Sunset.png").path, contents: Data([0x89]))
    FileManager.default.createFile(atPath: tiles.appendingPathComponent("save-aspect/Cosmos.jpg").path, contents: Data([0xFF]))
    FileManager.default.createFile(atPath: tiles.appendingPathComponent("save-aspect-4k/Green.jpg").path, contents: Data([0xFF]))
    try Data("copyright".utf8).write(to: tiles.appendingPathComponent("COPYRIGHT"))
    FileManager.default.createFile(atPath: sounds.appendingPathComponent("move.wav").path, contents: Data([0x52]))
    FileManager.default.createFile(atPath: sounds.appendingPathComponent("gamewon.wav").path, contents: Data([0x52]))
    FileManager.default.createFile(atPath: sounds.appendingPathComponent("notes.txt").path, contents: Data([0x61]))

    let library = AssetLibrary.discover(roots: [root])
    #expect(library.tiles.first { $0.id == "Baize.png" }?.scale == .tile)
    #expect(library.tiles.first { $0.id == "stretch/Sunset.png" }?.scale == .stretch)
    #expect(library.tiles.first { $0.id == "save-aspect/Cosmos.jpg" }?.scale == .aspect)
    #expect(library.tiles.first { $0.id == "save-aspect-4k/Green.jpg" }?.scale == .aspect)
    #expect(library.tiles.contains { $0.id == "COPYRIGHT" } == false)
    #expect(library.sounds.url(named: "move")?.lastPathComponent == "move.wav")
    #expect(library.sounds.url(named: "gamewon") != nil)
    #expect(library.sounds.url(named: "notes") == nil)
    #expect(AppearanceID.feltRawValue(in: AppearanceID.felt("burgundy")) == "burgundy")
    #expect(AppearanceID.tileRelativePath(in: AppearanceID.tile("Baize.png")) == "Baize.png")
    #expect(library.tile(tableID: AppearanceID.tile("Baize.png"))?.name == "Baize")
}

@Test func installedDataTreeProvidesTilesAndSounds() throws {
    let start = URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true)
    let library = AssetLibrary.discover(roots: AssetLibrary.searchRoots(start: start))
    let baize = try #require(library.tiles.first { $0.id == "Baize.png" })
    #expect(baize.scale == .tile)
    let sunset = try #require(library.tiles.first { $0.id == "stretch/Sunset.png" })
    #expect(sunset.scale == .stretch)
    let cosmos = try #require(library.tiles.first { $0.id == "save-aspect/Cosmos.jpg" })
    #expect(cosmos.scale == .aspect)
    #expect(library.sounds.url(named: "deal01") != nil)
    #expect(library.sounds.url(named: "turnwaste") != nil)
    #expect(library.sounds.url(named: "undo") != nil)
}

private func writeCardset(_ folder: URL, config: String) throws {
    try config.write(to: folder.appendingPathComponent("config.txt"), atomically: true, encoding: .utf8)
}

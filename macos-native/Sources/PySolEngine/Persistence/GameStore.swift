import Foundation

public enum GameStoreError: Error, Equatable {
    case unsupportedVersion(Int)
    case invalidDocument
}

/// JSON files for the current deal and the player profile.
/// The directory is injected so tests never write to Application Support.
public struct GameStore: Sendable {
    public static let profileFileName = "profile.json"
    public static let sessionFileName = "current-game.json"
    public static let invalidSessionFileName = "current-game.invalid.json"
    /// Where an unreadable profile is moved so the next autosave cannot overwrite it.
    public static let invalidProfileFileName = "profile.invalid.json"
    /// The deal that was left so the player can return to it.
    public static let previousSessionFileName = "previous-game.json"
    public static let folderName = "PySolNative"

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Application Support / PySolNative, resolved when the app runs.
    /// If the system URL list is empty, the user's own Library/Application Support is used.
    /// The temporary folder is avoided: the system may clear it and another process of the
    /// same user could plant a symlink there before the app writes.
    public static func applicationSupportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library", isDirectory: true)
                .appendingPathComponent("Application Support", isDirectory: true)
        return base.appendingPathComponent(folderName, isDirectory: true)
    }

    public func loadProfile() throws -> PlayerProfile {
        let url = directory.appendingPathComponent(Self.profileFileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return PlayerProfile()
        }
        let data = try Data(contentsOf: url)
        do {
            return try Self.decoder.decode(PlayerProfile.self, from: data)
        } catch {
            throw GameStoreError.invalidDocument
        }
    }

    public func saveProfile(_ profile: PlayerProfile) throws {
        try write(profile, to: directory.appendingPathComponent(Self.profileFileName))
    }

    public func loadSession() throws -> SavedSession? {
        try readSession(Self.sessionFileName)
    }

    public func saveSession(_ session: SavedSession) throws {
        try write(session, to: directory.appendingPathComponent(Self.sessionFileName))
    }

    public func clearSession() throws {
        try remove(Self.sessionFileName)
    }

    /// Moves an unreadable profile aside so the next autosave cannot overwrite the player's
    /// statistics and favorites with the defaults.
    public func quarantineProfile() {
        let source = directory.appendingPathComponent(Self.profileFileName)
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        let dest = directory.appendingPathComponent(Self.invalidProfileFileName)
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.moveItem(at: source, to: dest)
    }

    /// Moves a rejected or corrupted session file aside so it cannot loop on the next launch.
    public func quarantineSession() {
        let source = directory.appendingPathComponent(Self.sessionFileName)
        guard FileManager.default.fileExists(atPath: source.path) else { return }
        let dest = directory.appendingPathComponent(Self.invalidSessionFileName)
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.moveItem(at: source, to: dest)
    }

    public func loadPreviousSession() throws -> SavedSession? {
        try readSession(Self.previousSessionFileName)
    }

    public func savePreviousSession(_ session: SavedSession) throws {
        try write(session, to: directory.appendingPathComponent(Self.previousSessionFileName))
    }

    public func clearPreviousSession() throws {
        try remove(Self.previousSessionFileName)
    }

    private func readSession(_ fileName: String) throws -> SavedSession? {
        let url = directory.appendingPathComponent(fileName)
        guard FileManager.default.fileExists(atPath: url.path) else {
            return nil
        }
        let data = try Data(contentsOf: url)
        let session: SavedSession
        do {
            session = try Self.decoder.decode(SavedSession.self, from: data)
        } catch {
            throw GameStoreError.invalidDocument
        }
        guard session.version == SavedSession.currentVersion else {
            throw GameStoreError.unsupportedVersion(session.version)
        }
        guard SavedSession.isValidDuration(session.elapsedSeconds) else {
            throw GameStoreError.invalidDocument
        }
        return session
    }

    private func remove(_ fileName: String) throws {
        let url = directory.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.removeItem(at: url)
        }
    }

    private func write<T: Encodable>(_ value: T, to url: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try Self.encoder.encode(value)
        try data.write(to: url, options: .atomic)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }

    private static var decoder: JSONDecoder {
        JSONDecoder()
    }
}

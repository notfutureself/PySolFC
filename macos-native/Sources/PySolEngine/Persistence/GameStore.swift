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
    public static let folderName = "PySolNative"

    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Application Support / PySolNative, resolved when the app runs.
    /// If the system URL list is empty, a temporary folder with the same name is used.
    public static func applicationSupportDirectory() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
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
        let url = directory.appendingPathComponent(Self.sessionFileName)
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
        return session
    }

    public func saveSession(_ session: SavedSession) throws {
        try write(session, to: directory.appendingPathComponent(Self.sessionFileName))
    }

    public func clearSession() throws {
        let url = directory.appendingPathComponent(Self.sessionFileName)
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

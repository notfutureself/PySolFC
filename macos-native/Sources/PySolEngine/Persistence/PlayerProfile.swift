import Foundation

/// Which card-handling samples the table plays. Deck ("Baralho") is the default for new players.
public enum CardSoundSet: String, Codable, Equatable, Sendable, CaseIterable {
    /// The bundled CC0 card recordings in `DeckSounds`.
    case deck
    /// Kenney Casino Audio clips bundled with the native app.
    case casino

    /// Older builds saved `"classic"` for the original PySolFC samples, which are no longer bundled.
    /// That choice, and any unknown value, reads as Deck so the table never looks for a missing file.
    public init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = raw == CardSoundSet.casino.rawValue ? .casino : .deck
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Legacy card motion choice. The table now always draws solid overlap: the card underneath
/// stays fully drawn and the moving card comes over it and covers it. The fade choice was removed;
/// this type only remains so profiles saved by older builds still decode.
public enum CardMotionStyle: String, Codable, Equatable, Sendable, CaseIterable {
    /// Legacy value from older profiles. Read as solid overlap.
    case fade
    /// The card underneath stays fully drawn. The other card comes over it and covers it.
    case overlap
}

/// How far apart cascade cards fan down a column. Normal is the original layout.
public enum CardSpacing: String, Codable, Equatable, Sendable, CaseIterable {
    case compact
    case normal
    case relaxed

    /// Multiplier applied to the face-up and face-down fan offsets.
    public var fanFactor: Double {
        switch self {
        case .compact: 0.7
        case .normal: 1
        case .relaxed: 1.35
        }
    }
}

/// Statistics, favorites, the deal number last chosen for each game, the interface language,
/// and the optional cardset, table, sound, hint, and motion choices.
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
    /// Deck plays the bundled CC0 card recordings. Casino plays the Kenney clips.
    public var soundSet: CardSoundSet
    /// Master volume, reversed undo, and the per-event choices.
    public var soundSettings: SoundSettings
    /// Orange outlines on legal places while a card is selected. A hint the player asks for is separate.
    public var automaticHints: Bool
    /// Background winnability check for games that finished inside the automatic budget.
    public var automaticSolver: Bool
    /// Always `.overlap`. Kept so older saved profiles keep their key; a stored `"fade"` reads as overlap.
    /// Cascade fan spacing. Compact fits long Spider and Klondike columns; relaxed shows more of each card.
    public var cardSpacing: CardSpacing
    public var cardMotion: CardMotionStyle {
        get { .overlap }
        set { _ = newValue }
    }

    public init(
        stats: [String: GameStats] = [:],
        favorites: [String] = [],
        dealNumbers: [String: Int] = [:],
        language: AppLanguage = .system,
        cardsetID: String = AppearanceID.classicCardset,
        tableID: String = AppearanceID.defaultTable,
        soundEnabled: Bool = true,
        soundSet: CardSoundSet = .deck,
        soundSettings: SoundSettings = SoundSettings(),
        automaticHints: Bool = true,
        automaticSolver: Bool = false,
        cardSpacing: CardSpacing = .relaxed,
        cardMotion: CardMotionStyle = .overlap
    ) {
        self.stats = stats
        self.favorites = favorites
        self.dealNumbers = dealNumbers
        self.language = language
        self.cardsetID = cardsetID
        self.tableID = tableID
        self.soundEnabled = soundEnabled
        self.soundSet = soundSet
        self.soundSettings = soundSettings
        self.automaticHints = automaticHints
        self.automaticSolver = automaticSolver
        self.cardSpacing = cardSpacing
        self.cardMotion = .overlap
        _ = cardMotion
    }

    private enum CodingKeys: String, CodingKey {
        case stats
        case favorites
        case dealNumbers
        case language
        case cardsetID
        case tableID
        case soundEnabled
        case soundSet
        case soundSettings
        case automaticHints
        case automaticSolver
        case cardMotion
        case cardMotionStyle
        case cardSpacing
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        stats = try container.decodeIfPresent([String: GameStats].self, forKey: .stats) ?? [:]
        favorites = try container.decodeIfPresent([String].self, forKey: .favorites) ?? []
        dealNumbers = try container.decodeIfPresent([String: Int].self, forKey: .dealNumbers) ?? [:]
        language = try container.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
        cardsetID = try container.decodeIfPresent(String.self, forKey: .cardsetID) ?? AppearanceID.classicCardset
        tableID = try container.decodeIfPresent(String.self, forKey: .tableID) ?? AppearanceID.defaultTable
        soundEnabled = try container.decodeIfPresent(Bool.self, forKey: .soundEnabled) ?? true
        soundSet = (try? container.decodeIfPresent(CardSoundSet.self, forKey: .soundSet)) ?? .deck
        soundSettings = (try? container.decodeIfPresent(SoundSettings.self, forKey: .soundSettings)) ?? SoundSettings()
        automaticHints = try container.decodeIfPresent(Bool.self, forKey: .automaticHints) ?? true
        automaticSolver = try container.decodeIfPresent(Bool.self, forKey: .automaticSolver) ?? false
        // Missing or unknown values fall back to the default spacing, Relaxed (Amplo).
        // A profile that saved a spacing keeps that choice.
        cardSpacing = (try? container.decodeIfPresent(CardSpacing.self, forKey: .cardSpacing)) ?? .relaxed
        // Older builds saved "fade" (or used the key cardMotionStyle). Both read without error,
        // and the table always uses solid overlap now.
        if (try? container.decodeIfPresent(String.self, forKey: .cardMotion)) == nil {
            _ = try? container.decodeIfPresent(String.self, forKey: .cardMotionStyle)
        }
        cardMotion = .overlap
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
        try container.encode(soundSet, forKey: .soundSet)
        try container.encode(soundSettings, forKey: .soundSettings)
        try container.encode(automaticHints, forKey: .automaticHints)
        try container.encode(automaticSolver, forKey: .automaticSolver)
        try container.encode(cardSpacing, forKey: .cardSpacing)
        try container.encode(CardMotionStyle.overlap, forKey: .cardMotion)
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
        DealNumberLimits.clamp(dealNumbers[gameID] ?? 1)
    }

    public mutating func noteDeal(_ number: Int, for gameID: String) {
        dealNumbers[gameID] = DealNumberLimits.clamp(number)
    }

    /// Brings deal numbers restored from a saved profile into the allowed range.
    public mutating func clampDealNumbers() {
        for (id, number) in dealNumbers {
            dealNumbers[id] = DealNumberLimits.clamp(number)
        }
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

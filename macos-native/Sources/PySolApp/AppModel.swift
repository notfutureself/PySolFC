import AppKit
import Foundation
import SwiftUI
import PySolEngine

struct CardSelection: Equatable {
    var pile: Int
    var index: Int
    var count: Int
}

struct DragSession: Equatable {
    var pile: Int
    var anchorIndex: Int
    var translation: CGSize
}

@MainActor
@Observable
final class AppModel {
    private let store: GameStore
    private var clock: Task<Void, Never>?
    private var clickTask: Task<Void, Never>?
    private var hintTask: Task<Void, Never>?
    private var replayTask: Task<Void, Never>?
    private var lastDragEnded: Date?

    var game: PlayableGame
    var profile: PlayerProfile
    var library: AssetLibrary
    var theme: FeltTheme
    private let art = CardArt()
    private let sounds = SoundBoard()

    var searchText = ""
    var favoritesOnly = false
    var showStats = false
    var showRules = false
    var rulesTarget = "klondike"
    var dealField = "1"
    var elapsed: Double = 0
    var resultRecorded = false
    var selection: CardSelection?
    var hintMove: Move?
    var statusNote: String?
    var drag: DragSession?
    var legalMoves: [Move] = []
    var isReplaying = false

    init() {
        let store = GameStore(directory: GameStore.applicationSupportDirectory())
        self.store = store
        let library = AssetLibrary.discoverInstalled()
        self.library = library
        var loaded = (try? store.loadProfile()) ?? PlayerProfile()
        let savedTheme = FeltTheme(rawValue: UserDefaults.standard.string(forKey: Self.themeKey) ?? "") ?? .classicGreen
        if loaded.tableID == AppearanceID.defaultTable, savedTheme != .classicGreen {
            loaded.tableID = AppearanceID.felt(savedTheme.rawValue)
        }
        if loaded.cardsetID != AppearanceID.builtinCardset, library.cardset(id: loaded.cardsetID) == nil {
            loaded.cardsetID = AppearanceID.builtinCardset
        }
        if AppearanceID.tileRelativePath(in: loaded.tableID) != nil, library.tile(tableID: loaded.tableID) == nil {
            loaded.tableID = AppearanceID.felt(savedTheme.rawValue)
        }
        let restored: PlayableGame
        let restoredElapsed: Double
        let restoredRecorded: Bool
        if let session = try? store.loadSession(),
           var game = GameCatalog.make(id: session.gameID, dealNumber: session.state.dealNumber),
           session.apply(to: &game) {
            restored = game
            restoredElapsed = session.elapsedSeconds
            restoredRecorded = session.resultRecorded
            loaded.noteDeal(session.state.dealNumber, for: session.gameID)
        } else {
            let id = loaded.favorites.first ?? "klondike"
            restored = Self.make(id: id, dealNumber: loaded.dealNumber(for: id))
            restoredElapsed = 0
            restoredRecorded = false
        }
        profile = loaded
        theme = Self.felt(in: loaded.tableID) ?? savedTheme
        sounds.enabled = loaded.soundEnabled
        sounds.use(library.sounds)
        game = restored
        elapsed = restoredElapsed
        resultRecorded = restoredRecorded
        dealField = String(restored.state.dealNumber)
        rulesTarget = restored.metadata.id
        reloadMoves()
        startClock()
    }

    var canUndo: Bool { game.history.canUndo && !isReplaying }
    var canRedo: Bool { game.history.canRedo && !isReplaying }
    var canDealStock: Bool { game.canDealStock() && !game.state.won && !isReplaying }
    var timeText: String { ClockFormat.string(seconds: elapsed) }

    var catalogLanguage: CatalogLanguage {
        profile.language.resolved()
    }

    func text(_ key: String) -> String {
        StringCatalog.text(key, catalogLanguage)
    }

    func gameTitle(_ meta: GameMetadata) -> String {
        StringCatalog.text("game.\(meta.id).name", catalogLanguage)
    }

    func categoryTitle(_ category: String) -> String {
        StringCatalog.text(StringCatalog.categoryKey(for: category), catalogLanguage)
    }

    func difficultyTitle(_ difficulty: Difficulty) -> String {
        StringCatalog.text(difficulty.localizationKey, catalogLanguage)
    }

    func rulesText(_ meta: GameMetadata) -> String {
        StringCatalog.text("game.\(meta.id).rules", catalogLanguage)
    }

    func languageTitle(_ language: AppLanguage) -> String {
        StringCatalog.languageTitle(language, displayedIn: catalogLanguage)
    }

    func feltTitle(_ theme: FeltTheme) -> String {
        text(theme.localizationKey)
    }

    var activeCardset: CardsetInfo? {
        library.cardset(id: profile.cardsetID)
    }

    var activeTile: TableTileInfo? {
        library.tile(tableID: profile.tableID)
    }

    func faceImage(for card: Card) -> NSImage? {
        guard card.faceUp, let cardset = activeCardset else { return nil }
        return art.image(at: cardset.faceURL(rank: card.rank, suit: card.suit))
    }

    func backImage() -> NSImage? {
        guard let cardset = activeCardset else { return nil }
        return art.image(at: cardset.backURL)
    }

    func tileImage() -> NSImage? {
        guard let tile = activeTile else { return nil }
        return art.image(at: tile.url)
    }

    func selectFelt(_ theme: FeltTheme) {
        self.theme = theme
        profile.tableID = AppearanceID.felt(theme.rawValue)
        UserDefaults.standard.set(theme.rawValue, forKey: Self.themeKey)
        persist()
    }

    func selectTile(_ tile: TableTileInfo) {
        profile.tableID = AppearanceID.tile(tile.id)
        persist()
    }

    func selectCardset(_ id: String) {
        if id != AppearanceID.builtinCardset, library.cardset(id: id) == nil { return }
        profile.cardsetID = id
        persist()
    }

    func setSoundEnabled(_ enabled: Bool) {
        profile.soundEnabled = enabled
        sounds.enabled = enabled
        persist()
    }

    private static func felt(in tableID: String) -> FeltTheme? {
        guard let raw = AppearanceID.feltRawValue(in: tableID) else { return nil }
        return FeltTheme(rawValue: raw)
    }

    func movesLabel(_ count: Int) -> String {
        StringCatalog.format(count == 1 ? "toolbar.move.one" : "toolbar.move.many", catalogLanguage, count)
    }

    func passLabel(_ round: Int) -> String {
        StringCatalog.format("toolbar.pass", catalogLanguage, round)
    }

    func scoreLabel(_ score: Int) -> String {
        StringCatalog.format("toolbar.score", catalogLanguage, score)
    }

    func winDetail() -> String {
        StringCatalog.format("win.detail", catalogLanguage, movesLabel(game.state.moveCount), timeText)
    }

    func phrase(_ move: Move) -> String {
        MovePhrases.describe(move, state: game.state, language: catalogLanguage)
    }

    func setLanguage(_ language: AppLanguage) {
        profile.language = language
        if let hintMove {
            statusNote = phrase(hintMove)
        }
        persist()
    }

    var visibleGames: [GameMetadata] {
        let query = searchText.lowercased().filter { !$0.isWhitespace }
        return GameCatalog.allMetadata.filter { meta in
            if favoritesOnly && !profile.isFavorite(meta.id) { return false }
            if query.isEmpty { return true }
            return searchBlob(meta).contains(query)
        }
    }

    var visibleCategories: [String] {
        var seen: [String] = []
        for meta in visibleGames where !seen.contains(meta.category) {
            seen.append(meta.category)
        }
        return seen
    }

    func games(in category: String) -> [GameMetadata] {
        visibleGames.filter { $0.category == category }
    }

    func newDeal() {
        guard !isReplaying else { return }
        closeDeal()
        let number = game.state.dealNumber + 1
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            game.newDeal(number: number)
        }
        profile.noteDeal(number, for: game.metadata.id)
        beginFreshDeal()
    }

    func restartDeal() {
        guard !isReplaying else { return }
        closeDeal()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            game.restartDeal()
        }
        beginFreshDeal()
    }

    func commitDealField() {
        guard !isReplaying else { return }
        guard let number = Int(dealField.trimmingCharacters(in: .whitespaces)), number >= 0 else {
            dealField = String(game.state.dealNumber)
            return
        }
        closeDeal()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            game.newDeal(number: number)
        }
        profile.noteDeal(number, for: game.metadata.id)
        beginFreshDeal()
    }

    func surpriseMe() {
        guard !isReplaying else { return }
        var generator = SystemRandomNumberGenerator()
        let id = GameCatalog.surpriseID(excluding: game.metadata.id, using: &generator)
        selectGame(id)
    }

    func selectGame(_ id: String) {
        guard id != game.metadata.id, !isReplaying else { return }
        guard GameCatalog.metadata(id: id) != nil else { return }
        closeDeal()
        let number = profile.dealNumber(for: id)
        // A different ruleset has a different pile count. Animating that swap keeps the old
        // slot views alive for a frame and they index the new, shorter pile array.
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            game = Self.make(id: id, dealNumber: number)
        }
        beginFreshDeal()
    }

    func toggleFavorite(_ id: String) {
        profile.toggleFavorite(id)
        persist()
    }

    func presentRules(for id: String? = nil) {
        rulesTarget = id ?? game.metadata.id
        showRules = true
    }

    func undo() {
        guard canUndo else { return }
        cancelReplay()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            _ = game.undo()
        }
        selection = nil
        clearHint()
        drag = nil
        reloadMoves()
        persist()
        play("undo")
    }

    func redo() {
        guard canRedo else { return }
        cancelReplay()
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            _ = game.redo()
        }
        selection = nil
        clearHint()
        drag = nil
        reloadMoves()
        let wonBefore = game.state.won
        finishIfWon()
        persist()
        if !wonBefore {
            play("redo")
        }
    }

    func showHint() {
        guard !isReplaying, !game.state.won else { return }
        if let hint = game.hint() {
            hintMove = hint
            statusNote = phrase(hint)
        } else if game.canDealStock() {
            hintMove = Move(action: .stockDeal, label: "Deal from the stock")
            statusNote = text("status.dealFromStock")
        } else {
            hintMove = nil
            statusNote = text("status.noMoves")
        }
        hintTask?.cancel()
        hintTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard let self, !Task.isCancelled else { return }
            self.clearHint()
        }
    }

    func autoComplete() {
        guard !isReplaying, !game.state.won else { return }
        cancelReplay()
        isReplaying = true
        var moves: [Move] = []
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            moves = game.autoComplete()
            if !moves.isEmpty {
                for _ in moves {
                    _ = game.undo()
                }
            }
        }
        reloadMoves()
        guard !moves.isEmpty else {
            isReplaying = false
            statusNote = text("status.nothingToFinish")
            return
        }
        replayTask = Task { @MainActor [weak self] in
            guard let self else { return }
            for move in moves {
                if Task.isCancelled { break }
                try? await Task.sleep(for: .milliseconds(150))
                if Task.isCancelled { break }
                _ = self.apply(move)
            }
            self.isReplaying = false
            if self.game.state.won {
                self.sounds.play("gamewon")
            }
            self.persist()
        }
    }

    func dealStock() {
        guard canDealStock else { return }
        _ = apply(Move(action: .stockDeal, label: "Deal"))
    }

    func scheduleClick(_ hit: TableHit?) {
        if let lastDragEnded, Date().timeIntervalSince(lastDragEnded) < 0.25 { return }
        clickTask?.cancel()
        clickTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(200))
            guard let self, !Task.isCancelled else { return }
            self.handleClick(hit)
        }
    }

    func doubleClick(_ hit: TableHit) {
        clickTask?.cancel()
        guard !isReplaying, !game.state.won else { return }
        guard let move = preferredDoubleClick(hit), game.isLegal(move) else { return }
        _ = apply(move)
    }

    func updateDrag(frame: CardFrame, translation: CGSize) {
        guard !isReplaying, !game.state.won else { return }
        clickTask?.cancel()
        let candidate = CardSelection(pile: frame.pile, index: frame.index, count: frame.count)
        guard !matchingMoves(candidate).isEmpty else { return }
        if drag == nil {
            drag = DragSession(pile: frame.pile, anchorIndex: frame.index, translation: translation)
            selection = candidate
        } else if drag?.pile == frame.pile && drag?.anchorIndex == frame.index {
            drag?.translation = translation
        }
    }

    func endDrag(at location: CGPoint) {
        lastDragEnded = Date()
        clickTask?.cancel()
        guard let drag else { return }
        let current = CardSelection(pile: drag.pile, index: drag.anchorIndex, count: suffixCount(pile: drag.pile, index: drag.anchorIndex))
        self.drag = nil
        guard !isReplaying, !game.state.won else { return }
        guard let hit = TableGeometry.build(game: game).hit(location, slop: 16) else { return }
        if let move = move(from: current, to: hit) {
            _ = apply(move)
        }
    }

    func dragOffset(for frame: CardFrame) -> CGSize {
        guard let drag, drag.pile == frame.pile, frame.index >= drag.anchorIndex else { return .zero }
        return drag.translation
    }

    func isLifted(_ frame: CardFrame) -> Bool {
        guard let drag, drag.pile == frame.pile else { return false }
        return frame.index >= drag.anchorIndex
    }

    func isSelected(pile: Int, index: Int) -> Bool {
        guard let selection, selection.pile == pile else { return false }
        if game.metadata.id == "accordion" {
            return index == selection.index
        }
        return index >= selection.index
    }

    func isDestination(pile: Int, index: Int?) -> Bool {
        guard let selection else { return false }
        for move in matchingMoves(selection) {
            switch move.action {
            case .transfer(_, let to, _):
                if to == pile { return index == nil || isTop(pile: pile, index: index) }
            case .pairRemove(let first, let second):
                let other = first == selection.pile ? second : first
                if other == pile { return true }
            case .singleRemove:
                if pilesContain(pile), game.state.piles[pile].kind == .foundation { return true }
            case .accordion(_, let to):
                if pile == AccordionGame.rowIndex && index == to { return true }
            case .stockDeal:
                break
            }
        }
        return false
    }

    func isHinted(pile: Int, index: Int?) -> Bool {
        guard let hintMove else { return false }
        switch hintMove.action {
        case .transfer(let from, let to, let count):
            if pile == to { return index == nil || isTop(pile: pile, index: index) }
            if pile == from {
                guard pilesContain(from) else { return false }
                guard let index else { return true }
                let total = game.state.piles[from].cards.count
                return index >= total - count
            }
            return false
        case .pairRemove(let first, let second):
            return pile == first || pile == second
        case .singleRemove(let source):
            if pile == source { return true }
            return game.metadata.id == "aces-up" && pilesContain(pile) && game.state.piles[pile].kind == .foundation
        case .accordion(let from, let to):
            return pile == AccordionGame.rowIndex && (index == from || index == to)
        case .stockDeal:
            guard pilesContain(pile) else { return false }
            return game.state.piles[pile].kind == .talon
        }
    }

    func card(at frame: CardFrame) -> Card? {
        guard pilesContain(frame.pile) else { return nil }
        return game.state.piles[frame.pile].cards.first { $0.id == frame.cardID }
    }

    func placeholder(for slot: SlotFrame) -> String {
        guard pilesContain(slot.pile) else { return "" }
        let pile = game.state.piles[slot.pile]
        guard pile.cards.isEmpty else { return "" }
        switch pile.kind {
        case .foundation:
            if let rank = game.state.baseRank { return rank.symbol }
            if let suit = pile.suit { return suit.symbol }
            return "A"
        case .talon:
            return game.canDealStock() ? "↻" : ""
        case .freeCell:
            return "·"
        case .waste, .reserve, .tableau:
            return ""
        }
    }

    func badge(for slot: SlotFrame) -> String? {
        guard pilesContain(slot.pile) else { return nil }
        let pile = game.state.piles[slot.pile]
        switch pile.kind {
        case .talon:
            return pile.cards.isEmpty ? nil : "\(pile.cards.count)"
        case .waste, .reserve:
            return pile.cards.count > 1 ? "\(pile.cards.count)" : nil
        case .foundation, .tableau, .freeCell:
            return nil
        }
    }

    var rulesMetadata: GameMetadata {
        GameCatalog.metadata(id: rulesTarget) ?? game.metadata
    }

    private func searchBlob(_ meta: GameMetadata) -> String {
        let parts = CatalogLanguage.allCases.flatMap { language in
            [
                StringCatalog.text("game.\(meta.id).name", language),
                StringCatalog.text("game.\(meta.id).rules", language),
                StringCatalog.text(StringCatalog.categoryKey(for: meta.category), language),
                StringCatalog.text(meta.difficulty.localizationKey, language)
            ]
        }
        return parts.joined(separator: "\n").lowercased().filter { !$0.isWhitespace }
    }

    private static let themeKey = "PySolNative.felt"

    private static func make(id: String, dealNumber: Int) -> PlayableGame {
        if let game = GameCatalog.make(id: id, dealNumber: dealNumber) {
            return game
        }
        guard let klondike = GameCatalog.make(id: "klondike", dealNumber: 1) else {
            preconditionFailure("Klondike is missing from the catalog")
        }
        return klondike
    }

    private func beginFreshDeal() {
        elapsed = 0
        resultRecorded = false
        selection = nil
        drag = nil
        clearHint()
        dealField = String(game.state.dealNumber)
        rulesTarget = game.metadata.id
        reloadMoves()
        persist()
        play("deal01")
    }

    private func closeDeal() {
        if game.state.won {
            finishIfWon()
        } else {
            abandonIfNeeded()
        }
    }

    private func abandonIfNeeded() {
        guard !resultRecorded, game.state.moveCount > 0, !game.state.won else { return }
        var session = currentSession()
        SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: false)
        resultRecorded = session.resultRecorded
    }

    private func finishIfWon() {
        guard game.state.won else { return }
        let alreadyRecorded = resultRecorded
        var session = currentSession()
        SessionBookkeeping.recordIfNeeded(profile: &profile, session: &session, won: true)
        resultRecorded = session.resultRecorded
        if !alreadyRecorded && resultRecorded {
            play("gamewon")
        }
    }

    @discardableResult
    private func apply(_ move: Move) -> Bool {
        var played = false
        withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
            played = game.apply(move)
        }
        guard played else { return false }
        selection = nil
        drag = nil
        clearHint()
        reloadMoves()
        let wonBefore = game.state.won
        if !wonBefore {
            noteMove(move)
        }
        finishIfWon()
        persist()
        return true
    }

    private func noteMove(_ move: Move) {
        switch move.action {
        case .stockDeal:
            play(move.label == "Turn the waste" ? "turnwaste" : "dealwaste")
        case .pairRemove:
            play("droppair")
        case .singleRemove:
            play("drop")
        case .transfer, .accordion:
            play("move")
        }
    }

    private func play(_ name: String) {
        guard !isReplaying else { return }
        sounds.play(name)
    }

    private func handleClick(_ hit: TableHit?) {
        guard !isReplaying, !game.state.won else { return }
        guard let hit else {
            selection = nil
            return
        }
        if isPlainStock(hit) {
            dealStock()
            return
        }
        if let current = selection, isPyramidStock(hit), current.pile == PyramidGame.talonIndex, move(from: current, to: hit) == nil {
            dealStock()
            return
        }
        if let current = selection, let move = move(from: current, to: hit) {
            _ = apply(move)
            return
        }
        if let next = selection(for: hit) {
            let moves = matchingMoves(next)
            if moves.allSatisfy(isSingleRemove), let move = moves.first {
                _ = apply(move)
                return
            }
            selection = (next == selection) ? nil : next
            return
        }
        if isTalon(hit) {
            dealStock()
            return
        }
        selection = nil
    }

    private func preferredDoubleClick(_ hit: TableHit) -> Move? {
        guard pilesContain(hit.pile) else { return nil }
        let pile = game.state.piles[hit.pile]
        if pile.kind == .talon {
            if case .card(let frame) = hit {
                let candidate = CardSelection(pile: frame.pile, index: frame.index, count: frame.count)
                let moves = matchingMoves(candidate)
                if moves.count == 1 { return moves[0] }
                if !moves.isEmpty { return nil }
            }
            return Move(action: .stockDeal, label: "Deal")
        }
        guard case .card(let frame) = hit else { return nil }
        if frame.index == pile.cards.count - 1, let foundation = game.quickFoundationMove(from: frame.pile) {
            return foundation
        }
        let candidate = CardSelection(pile: frame.pile, index: frame.index, count: frame.count)
        let moves = matchingMoves(candidate)
        if let remove = moves.first(where: isSingleRemove) {
            return remove
        }
        let waste = moves.filter { move in
            guard case .transfer(_, let to, _) = move.action else { return false }
            return game.layout.waste.contains(to)
        }
        if waste.count == 1 { return waste[0] }
        let joins = moves.filter { if case .accordion = $0.action { return true } else { return false } }
        if let best = joins.max(by: { $0.hintScore < $1.hintScore }) {
            return best
        }
        if moves.count == 1 { return moves[0] }
        let foundations = moves.filter { move in
            guard case .transfer(_, let to, _) = move.action else { return false }
            return game.layout.foundations.contains(to)
        }
        return foundations.max { $0.hintScore < $1.hintScore }
    }

    private func selection(for hit: TableHit) -> CardSelection? {
        guard case .card(let frame) = hit else { return nil }
        let candidate = CardSelection(pile: frame.pile, index: frame.index, count: frame.count)
        return matchingMoves(candidate).isEmpty ? nil : candidate
    }

    private func matchingMoves(_ selection: CardSelection) -> [Move] {
        legalMoves.filter { move in
            switch move.action {
            case .transfer(let from, _, let count):
                return from == selection.pile && count == selection.count
            case .pairRemove(let first, let second):
                return selection.count == 1 && (first == selection.pile || second == selection.pile)
            case .singleRemove(let pile):
                guard pilesContain(pile) else { return false }
                let top = game.state.piles[pile].cards.count - 1
                return pile == selection.pile && selection.index == top
            case .accordion(let from, _):
                return game.metadata.id == "accordion"
                    && selection.pile == AccordionGame.rowIndex
                    && from == selection.index
            case .stockDeal:
                return false
            }
        }
    }

    private func move(from selection: CardSelection, to hit: TableHit) -> Move? {
        let destination = hit.pile
        for move in matchingMoves(selection) {
            switch move.action {
            case .transfer(_, let to, _):
                if to == destination && destination != selection.pile { return move }
            case .pairRemove(let first, let second):
                let other = first == selection.pile ? second : first
                if other == destination && other != selection.pile { return move }
            case .singleRemove:
                if destination != selection.pile && pilesContain(destination) && game.state.piles[destination].kind == .foundation {
                    return move
                }
            case .accordion(let from, let to):
                if case .card(let frame) = hit,
                   frame.pile == AccordionGame.rowIndex,
                   frame.index == to,
                   from == selection.index {
                    return move
                }
            case .stockDeal:
                break
            }
        }
        return nil
    }

    private func isSingleRemove(_ move: Move) -> Bool {
        if case .singleRemove = move.action { return true }
        return false
    }

    private func isPlainStock(_ hit: TableHit) -> Bool {
        isTalon(hit) && game.metadata.id != "pyramid"
    }

    private func isPyramidStock(_ hit: TableHit) -> Bool {
        game.metadata.id == "pyramid" && isTalon(hit)
    }

    private func isTalon(_ hit: TableHit) -> Bool {
        guard pilesContain(hit.pile) else { return false }
        return game.state.piles[hit.pile].kind == .talon
    }

    private func isTop(pile: Int, index: Int?) -> Bool {
        guard pilesContain(pile) else { return false }
        guard let index else { return true }
        return index == game.state.piles[pile].cards.count - 1
    }

    private func suffixCount(pile: Int, index: Int) -> Int {
        guard pilesContain(pile) else { return 1 }
        return max(1, game.state.piles[pile].cards.count - index)
    }

    private func pilesContain(_ index: Int) -> Bool {
        game.state.piles.indices.contains(index)
    }

    private func reloadMoves() {
        legalMoves = game.proposedMoves()
    }

    private func clearHint() {
        hintMove = nil
        statusNote = nil
        hintTask?.cancel()
    }

    private func cancelReplay() {
        replayTask?.cancel()
        replayTask = nil
        isReplaying = false
    }

    private func currentSession() -> SavedSession {
        SavedSession(game: game, elapsedSeconds: elapsed, resultRecorded: resultRecorded)
    }

    private func persist() {
        var session = currentSession()
        session.resultRecorded = resultRecorded
        try? store.saveSession(session)
        try? store.saveProfile(profile)
    }

    private func startClock() {
        clock?.cancel()
        clock = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                if !self.game.state.won && !self.isReplaying {
                    self.elapsed += 1
                    self.persist()
                }
            }
        }
    }
}

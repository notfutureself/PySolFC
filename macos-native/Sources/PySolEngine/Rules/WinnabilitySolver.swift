import Foundation

/// The position the solver remembers. Move count, score, the deal number, and the
/// undo stack are left out: they do not change which moves are legal. Checkpoints
/// stored on a `Move` are left out for the same reason.
public struct SolverPositionKey: Hashable, Sendable {
    fileprivate var bytes: [UInt8]
}

public enum SolverPosition {
    /// Piles, including which cards are face up, plus the round, the foundation
    /// base, and the sequence. Piles in a symmetry group are sorted first.
    public static func key(of game: some SolitaireGame) -> SolverPositionKey {
        var stamps = game.state.piles.map(PileStamp.init)
        var used = Array(repeating: false, count: stamps.count)
        for group in game.solverSymmetryGroups() {
            let indexes = group.filter { stamps.indices.contains($0) && !used[$0] }
            guard indexes.count > 1 else { continue }
            let ordered = indexes.map { stamps[$0] }.sorted()
            for (slot, index) in indexes.sorted().enumerated() {
                stamps[index] = ordered[slot]
                used[index] = true
            }
        }

        var bytes: [UInt8] = []
        bytes.reserveCapacity(stamps.count * 48)
        for stamp in stamps {
            bytes.append(stamp.kind)
            bytes.append(stamp.suit)
            write(UInt32(stamp.cards.count), into: &bytes)
            for card in stamp.cards {
                write(card, into: &bytes)
            }
        }
        write(UInt32(bitPattern: Int32(clamping: game.state.round)), into: &bytes)
        bytes.append(game.state.baseRank.map { UInt8(clamping: $0.rawValue) } ?? 255)
        write(UInt32(bitPattern: Int32(clamping: game.state.sequence)), into: &bytes)
        return SolverPositionKey(bytes: bytes)
    }

    private static func write(_ value: UInt32, into bytes: inout [UInt8]) {
        bytes.append(UInt8(value & 0xff))
        bytes.append(UInt8((value >> 8) & 0xff))
        bytes.append(UInt8((value >> 16) & 0xff))
        bytes.append(UInt8((value >> 24) & 0xff))
    }
}

private struct PileStamp: Comparable {
    var kind: UInt8
    var suit: UInt8
    var cards: [UInt32]

    init(_ pile: Pile) {
        kind = Self.kindCode(pile.kind)
        suit = pile.suit.map { UInt8(clamping: $0.rawValue) } ?? 255
        cards = pile.cards.map { card in
            let id = UInt32(truncatingIfNeeded: card.id)
            return (id << 1) | (card.faceUp ? 1 : 0)
        }
    }

    static func < (lhs: PileStamp, rhs: PileStamp) -> Bool {
        if lhs.kind != rhs.kind { return lhs.kind < rhs.kind }
        if lhs.suit != rhs.suit { return lhs.suit < rhs.suit }
        if lhs.cards.count != rhs.cards.count { return lhs.cards.count < rhs.cards.count }
        return lhs.cards.lexicographicallyPrecedes(rhs.cards)
    }

    private static func kindCode(_ kind: PileKind) -> UInt8 {
        switch kind {
        case .talon: 1
        case .waste: 2
        case .foundation: 3
        case .tableau: 4
        case .reserve: 5
        case .freeCell: 6
        }
    }
}

public enum SolverVerdict: String, Sendable, Equatable {
    case winnable
    case unwinnable
    case undetermined
}

public enum SolverStop: String, Sendable, Equatable {
    case solved
    case exhausted
    case nodeBudget
    case timeBudget
    case memoryBudget
    case cancelled
}

public struct SolverBudget: Sendable, Equatable {
    public var maxNodes: Int
    public var maxSeconds: Double
    public var maxTableEntries: Int

    public init(maxNodes: Int, maxSeconds: Double, maxTableEntries: Int) {
        self.maxNodes = maxNodes
        self.maxSeconds = maxSeconds
        self.maxTableEntries = maxTableEntries
    }
}

public struct SolverProgress: Sendable, Equatable {
    public var nodes: Int
    public var tableEntries: Int

    public init(nodes: Int, tableEntries: Int) {
        self.nodes = nodes
        self.tableEntries = tableEntries
    }
}

public struct SolverResult: Sendable, Equatable {
    public var verdict: SolverVerdict
    public var stop: SolverStop
    /// Moves that win from the position that was searched. Empty unless `verdict` is winnable.
    /// Kept so a later round can offer to play them. This round does not play them.
    public var route: [MoveAction]
    public var nodes: Int
    public var seconds: Double

    public static func make(verdict: SolverVerdict, stop: SolverStop, route: [MoveAction], nodes: Int, seconds: Double) -> SolverResult {
        SolverResult(verdict: verdict, stop: stop, route: route, nodes: nodes, seconds: seconds)
    }
}

/// Cooperative cancel flag. The search reads it on every position.
public final class SolverControl: @unchecked Sendable {
    private let lock = NSLock()
    private var cancelled = false

    public init() {}

    public func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
    }

    public var isCancelled: Bool {
        lock.lock()
        defer { lock.unlock() }
        return cancelled
    }
}

/// Depth-first search over copies of a game. One implementation serves every ruleset.
public enum WinnabilitySolver {
    public static func solve(
        game: PlayableGame,
        budget: SolverBudget,
        control: SolverControl,
        progress: (@Sendable (SolverProgress) -> Void)? = nil
    ) -> SolverResult {
        let clock = ContinuousClock()
        let started = clock.now
        func seconds() -> Double {
            let parts = started.duration(to: clock.now).components
            return Double(parts.seconds) + Double(parts.attoseconds) / 1e18
        }
        func finish(_ verdict: SolverVerdict, _ stop: SolverStop, route: [MoveAction], nodes: Int, table: Int) -> SolverResult {
            progress?(SolverProgress(nodes: nodes, tableEntries: table))
            let kept = verdict == .winnable ? route : []
            return SolverResult.make(verdict: verdict, stop: stop, route: kept, nodes: nodes, seconds: seconds())
        }

        if game.isWonState() {
            return finish(.winnable, .solved, route: [], nodes: 0, table: 0)
        }
        guard budget.maxNodes > 0, budget.maxSeconds > 0, budget.maxTableEntries > 0 else {
            return finish(.undetermined, .nodeBudget, route: [], nodes: 0, table: 0)
        }

        var root = game
        root.history.clear()
        let deadline = started + .milliseconds(max(1, Int(budget.maxSeconds * 1000)))
        var visited: Set<SolverPositionKey> = []
        var stack: [Frame] = []
        var route: [MoveAction] = []
        var nodes = 0

        func stopped() -> SolverStop? {
            if control.isCancelled || Task.isCancelled { return .cancelled }
            if clock.now >= deadline { return .timeBudget }
            return nil
        }

        func note() {
            if nodes == 1 || nodes % 400 == 0 {
                progress?(SolverProgress(nodes: nodes, tableEntries: visited.count))
            }
        }

        /// `.win` appends `edge` to the route. `.descend` pushes a frame and appends `edge`.
        func open(_ position: PlayableGame, edge: MoveAction?) -> Open {
            if let stop = stopped() { return .halt(stop) }
            nodes += 1
            if nodes > budget.maxNodes { return .halt(.nodeBudget) }
            note()
            if position.isWonState() {
                if let edge { route.append(edge) }
                return .win
            }
            let key = SolverPosition.key(of: position)
            if visited.contains(key) { return .dead }
            if visited.count >= budget.maxTableEntries { return .halt(.memoryBudget) }
            let moves = orderedMoves(for: position)
            visited.insert(key)
            if moves.isEmpty { return .dead }
            if let edge { route.append(edge) }
            stack.append(Frame(game: position, moves: moves, cursor: 0))
            return .descend
        }

        switch open(root, edge: nil) {
        case .win:
            return finish(.winnable, .solved, route: route, nodes: nodes, table: visited.count)
        case .dead:
            return finish(.unwinnable, .exhausted, route: [], nodes: nodes, table: visited.count)
        case .halt(let stop):
            return finish(.undetermined, stop, route: [], nodes: nodes, table: visited.count)
        case .descend:
            break
        }

        while let frame = stack.last {
            if let stop = stopped() {
                return finish(.undetermined, stop, route: [], nodes: nodes, table: visited.count)
            }
            if frame.cursor >= frame.moves.count {
                let finishingRoot = stack.count == 1
                stack.removeLast()
                if !finishingRoot, !route.isEmpty {
                    route.removeLast()
                }
                continue
            }
            let move = frame.moves[frame.cursor]
            stack[stack.count - 1].cursor += 1
            var child = frame.game
            child.performProposed(move)
            child.normalizeAfterMove()
            switch open(child, edge: move.action) {
            case .win:
                return finish(.winnable, .solved, route: route, nodes: nodes, table: visited.count)
            case .dead:
                break
            case .halt(let stop):
                return finish(.undetermined, stop, route: [], nodes: nodes, table: visited.count)
            case .descend:
                break
            }
        }

        return finish(.unwinnable, .exhausted, route: [], nodes: nodes, table: visited.count)
    }

    private static func orderedMoves(for game: PlayableGame) -> [Move] {
        let committed = game.solverCommittedMoves()
        var moves = committed.isEmpty ? game.proposedMoves() : committed
        moves.sort { $0.hintScore > $1.hintScore }
        var seen: Set<MoveAction> = []
        moves.removeAll { !seen.insert($0.action).inserted }
        return moves
    }
}

/// Plays a route with the game's own rules. True when the last position is won.
public enum SolverRoute {
    public static func wins(_ route: [MoveAction], from game: PlayableGame) -> Bool {
        var copy = game
        for action in route {
            guard copy.apply(Move(action: action, label: "")) else { return false }
        }
        return copy.isWonState()
    }
}

private struct Frame {
    var game: PlayableGame
    var moves: [Move]
    var cursor: Int
}

private enum Open {
    case win
    case dead
    case descend
    case halt(SolverStop)
}

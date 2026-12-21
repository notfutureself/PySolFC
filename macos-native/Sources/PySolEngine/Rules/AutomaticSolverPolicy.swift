import Foundation

/// Which games may run the solver on their own while the player moves.
///
/// The set is the result of measuring `WinnabilitySolver` on this Mac, not a
/// list chosen before those times existed. A game is included only when both
/// sampled deals (1 and 2) returned a determined verdict inside `automaticBudget`.
/// The manual check stays available either way.
///
/// Measured again on 20 Dec 2026, release build, after the search stopped
/// copying a whole game at every position. russian-solitaire still settles
/// both deals inside the automatic budget (unwinnable, 616 and 654 nodes,
/// about 0.002s). Deals 27 and 38 of that game are wins, so those two losses
/// are not a collapsed search. Klondike, FreeCell, Spider (1, 2, and 4 suits),
/// Yukon, TriPeaks, Pyramid, and Golf each hit the 40_000 node cap on at least
/// one of deals 1 and 2 while still inside 0.35s. Yukon deal 2 and TriPeaks
/// deal 2 are winnable, but the other sample of each game is not settled.
/// A faster search that still stops on the node cap does not join the set.
public enum AutomaticSolverPolicy {
    /// Short enough that a check between moves does not sit on the machine.
    public static let automaticBudget = SolverBudget(maxNodes: 40_000, maxSeconds: 0.35, maxTableEntries: 40_000)

    /// The button in the sidebar. Longer than automatic mode, and still bounded.
    public static let manualBudget = SolverBudget(maxNodes: 2_000_000, maxSeconds: 40, maxTableEntries: 500_000)

    /// Favorites named for this round, including each Spider deal in the catalog.
    public static let measuredGameIDs = [
        "russian-solitaire",
        "klondike",
        "freecell",
        "spider-1",
        "spider-2",
        "spider-4",
        "yukon",
        "tripeaks",
        "pyramid",
        "golf"
    ]

    /// russian-solitaire is the only measured game that settled both sample deals in time.
    public static let availableGameIDs: Set<String> = ["russian-solitaire"]

    public static func isAvailable(gameID: String) -> Bool {
        availableGameIDs.contains(gameID)
    }
}

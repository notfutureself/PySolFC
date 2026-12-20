import Foundation

/// Which games may run the solver on their own while the player moves.
///
/// The set is the result of measuring `WinnabilitySolver` on this Mac, not a
/// list chosen before those times existed. A game is included only when both
/// sampled deals (1 and 2) returned a determined verdict inside `automaticBudget`.
/// The manual check stays available either way.
///
/// Measured 20 Dec 2026. russian-solitaire finished both deals as unwinnable
/// (505 nodes in 0.125s, 565 nodes in 0.125s). A wider pass of deals 1...40
/// found real wins (deals 27 and 38) and proved most of the rest lost, so those
/// two short losses are not a collapsed search. Klondike, FreeCell, Spider
/// (1, 2, and 4 suits), Yukon, TriPeaks, Pyramid, and Golf each hit the time
/// limit on at least one of deals 1 and 2, including a patient 3 second pass.
public enum AutomaticSolverPolicy {
    /// Short enough that a check between moves does not sit on the machine.
    public static let automaticBudget = SolverBudget(maxNodes: 40_000, maxSeconds: 0.35, maxTableEntries: 40_000)

    /// The button in the sidebar. Longer than automatic mode, and still bounded.
    public static let manualBudget = SolverBudget(maxNodes: 1_000_000, maxSeconds: 20, maxTableEntries: 250_000)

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

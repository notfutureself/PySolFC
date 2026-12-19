# PySol Native progress

Native Apple Silicon (macOS arm64) Swift / SwiftUI port of a classic PySolFC solitaire set.
The upstream Python tree is the rules reference and is not modified by this port.

Target: `arm64-apple-macos14.0`, Swift 6, Foundation / SwiftUI / AppKit / CoreGraphics / AVFoundation only.

## Build and run (Apple Silicon macOS)

From the repository root:

```sh
cd macos-native
swift test
swift build
swift build -c release
```

`swift test` runs `PySolEngineTests`. `swift build` produces the `PySolApp` executable and the `PySolEngine` library. A double-clickable `.app` bundle is added in a later milestone.

## Completed milestones

### Milestone 1 — Package skeleton and engine core

- `Package.swift` products: `PySolEngine` library, `PySolEngineTests`, `PySolApp` (macOS 14+).
- Core models: `Suit`, `Rank`, `Card`, `Deck`, `PileKind`, `Pile`, `LayoutMap`, `Move`, `MoveAction`, `GameState`, `StateCheckpoint`, `SeededRNG` (xorshift64*, numbered deals), `UndoRedoStack`, `GameMetadata`, `Difficulty`.
- `SolitaireGame` protocol plus `RulePrimitives`, `HintEngine`, and `AutoComplete` so later games share one move, hint, undo, and safe-foundation path.
- App shell builds and links the engine. The playing table arrives with the games.

### Milestone 2a — Tableau games

Klondike (draw 1 and draw 3), FreeCell, Spider (1, 2, and 4 suits), Yukon, Baker's Dozen, Forty Thieves, and Canfield. Shared deal, move checks, hints, safe auto-complete, Spider suit removal, and undo/redo.

### Latest verification

- `swift test --disable-sandbox`: passed, 26 tests, 0 failures (Swift Testing). SwiftPM's sandbox cannot start in this environment, so the command includes `--disable-sandbox`.
- `swift build --disable-sandbox`: succeeded. The debug `PySolApp` binary is a Mach-O 64-bit executable `arm64`.

## Backlog

1. Milestone 2b — Pyramid, Golf, TriPeaks, Aces Up, and Accordion, with the same test bar.
2. Milestone 3 — JSON save/load, deal-number picker, per-game statistics, favorites.
3. Milestone 4 — SwiftUI game browser, Retina card table, drag and drop, menus, keyboard shortcuts.
4. Milestone 5 — `scripts/build-app.sh`, `PySolNative.app`, README, final verification.

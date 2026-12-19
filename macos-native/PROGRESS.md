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

### Latest verification

- `swift test --disable-sandbox`: passed, 9 tests, 0 failures (Swift Testing). The package manager sandbox is unavailable in this environment, so tests are run with `--disable-sandbox`. `swift build` links an `arm64` Mach-O executable.

## Backlog

1. Milestone 2 — Classic games (Klondike draw 1 and draw 3, FreeCell, Spider 1/2/4, Yukon, Pyramid, Golf, TriPeaks, Baker's Dozen, Forty Thieves, Canfield, Aces Up, Accordion) with legal moves, hints, auto-complete, and unit tests.
2. Milestone 3 — JSON save/load, deal-number picker, per-game statistics, favorites.
3. Milestone 4 — SwiftUI game browser, Retina card table, drag and drop, menus, keyboard shortcuts.
4. Milestone 5 — `scripts/build-app.sh`, `PySolNative.app`, README, final verification.

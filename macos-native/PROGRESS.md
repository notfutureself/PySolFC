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

`swift test` runs `PySolEngineTests`. `swift build` produces the `PySolApp` executable and the `PySolEngine` library.

A double-clickable bundle:

```sh
./scripts/build-app.sh
open PySolNative.app
```

See `README.md` for the full steps. The script builds the release binary, draws the icon, and checks that the executable is a Mach-O 64-bit `arm64` binary.

## Completed milestones

### Milestone 1 — Package skeleton and engine core

- `Package.swift` products: `PySolEngine` library, `PySolEngineTests`, `PySolApp` (macOS 14+).
- Core models: `Suit`, `Rank`, `Card`, `Deck`, `PileKind`, `Pile`, `LayoutMap`, `Move`, `MoveAction`, `GameState`, `StateCheckpoint`, `SeededRNG` (xorshift64*, numbered deals), `UndoRedoStack`, `GameMetadata`, `Difficulty`.
- `SolitaireGame` protocol plus `RulePrimitives`, `HintEngine`, and `AutoComplete` so later games share one move, hint, undo, and safe-foundation path.
- App shell builds and links the engine. The playing table arrives with the games.

### Milestone 2 — Classic games

- Tableau: Klondike (draw 1 and draw 3), FreeCell, Spider (1, 2, and 4 suits), Yukon, Baker's Dozen, Forty Thieves, Canfield.
- Pairing and one-deck: Pyramid (three stock passes, face-up stock card), Golf, TriPeaks (King-Ace wrap), Aces Up, Accordion.
- Legal and illegal moves, multi-card stacks, stock redeals, win detection, ranked hints, safe auto-complete, undo/redo symmetry.

### Milestone 3 — Persistence, stats, and seeded deals

- `GameStore` writes `profile.json` and `current-game.json` into an injected directory. The app default is Application Support / `PySolNative`, resolved at runtime.
- A saved session keeps the position, undo history, next move id, elapsed seconds, and a `resultRecorded` flag. Version is 1.
- Per-game stats: played, won, win rate, best time, fewest moves, current streak, best streak. A win updates the bests. A loss clears only the current streak.
- A finished win, or an abandoned deal with at least one move, counts once. Opening a deal and leaving it unmoved does not count.
- Favorites keep insertion order. The profile stores the deal number last used for each game.

### Milestone 4 — Native macOS interface

- Sidebar browser with categories, search, favorites, a rules popover, and a statistics sheet.
- Retina card faces drawn in a SwiftUI canvas: suits, indices, court frames, and patterned backs.
- Felt themes: Classic Green, Royal Blue, Burgundy, and Slate.
- Click to select and click to place, drag a card or a legal stack, double-click a card to a foundation (or the only legal play).
- Toolbar and Game menu: New Deal, Restart Deal, deal number, Undo, Redo, Hint, Auto-Complete.
- Keyboard shortcuts: Command-N, Command-R, Command-Z, Command-Shift-Z, H, and Space for the stock.
- Move counter, pass counter, score, and a timer. A short celebration appears on a win.
- The current deal is saved as the player plays. Statistics and favorites update through the store from milestone 3.

Run the app from the package directory:

```sh
swift run --disable-sandbox PySolApp
```

Saves go in the current user's Application Support folder, inside `PySolNative` (`profile.json` and `current-game.json`).

### Game switch crash

Switching from a game with more piles to a game with fewer piles crashed in the table. SwiftUI re-evaluated the previous game's slot indices against the new, shorter pile array (`TableView` indexed `state.piles[slot.pile]` with a stale slot).

- `TableCanvas` builds its geometry from the current `model.game` value in the same body, so slot indices and piles are one snapshot.
- The canvas uses `.id(model.game.metadata.id)`, so a different ruleset replaces the table instead of diffing the old slots.
- Choosing another game does not animate the pile swap.
- Every `state.piles[...]` read in the table and the app model checks `piles.indices.contains` first.
- `LayoutMap.isConsistent(pileCount:)` checks that a deal names every pile once. Tests cover every registered game, a redeal, the widest layout switched onto the narrowest, and every ordered pair of games.

### Milestone 5 — Native app bundle

- `scripts/build-app.sh` runs `swift build -c release --arch arm64`, packs `PySolNative.app` (`Info.plist`, `PkgInfo`, ad-hoc signature), and draws `AppIcon.icns` with CoreGraphics, `sips`, and `iconutil`.
- The script refuses a binary that is not `Mach-O 64-bit executable arm64`, including any `x86_64` slice.
- `README.md` covers tests, `swift run`, packaging, and where saves go.
- Running the script on this Mac produced `PySolNative.app`. `file` reported `Mach-O 64-bit executable arm64`. `codesign` reported `Mach-O thin (arm64)`.

### Localization — English and Brazilian Portuguese

- The only display languages are English (`en`) and Brazilian Portuguese (`pt-BR`). Other upstream translations are not included.
- The Game menu and the sidebar offer System Default, English, and Português do Brasil. The value is `language` in `profile.json`. A profile written before this field still loads, and the language defaults to System Default.
- System Default walks the preferred language list. Portuguese of any region uses `pt-BR`. Anything else uses English.
- Catalog strings cover the browser, menus, toolbar, felt names, statistics, rules, categories, difficulties, game names, empty states, the win banner, hint sentences, and card names.
- Tests require the English and Portuguese tables to have the same keys, with no empty values, and every registered game, category, and difficulty to be present in both.

### Latest verification

- `swift test --disable-sandbox`: passed, 45 tests, 0 failures (Swift Testing). SwiftPM's sandbox cannot start in this environment, so the command includes `--disable-sandbox`.
- `swift build --disable-sandbox`: succeeded. The debug `PySolApp` binary is a Mach-O 64-bit executable `arm64`.
- `./scripts/build-app.sh`: succeeded. The release executable inside `PySolNative.app` is a Mach-O 64-bit executable `arm64`.
- 15 games registered.

## Backlog

1. Load upstream cardsets, tiles, and sounds from `data/` when they are present, and keep the canvas cards as the fallback.
2. Port the remaining PySolFC families, one tested batch at a time.

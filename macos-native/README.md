# PySol

Native Apple Silicon solitaire for macOS. The app is shown as PySol. The bundle on disk is still `PySolNative.app`, and saves stay in an Application Support folder named `PySolNative`. The app is Swift 6 and SwiftUI, and it links only Apple frameworks: Foundation, SwiftUI, AppKit, CoreGraphics, and AVFoundation. It targets `arm64-apple-macos14.0`. There is no Python, Tcl/Tk, Rosetta, or third-party package.

The upstream Python tree is the rules reference. Building and running this app does not need it.

## Requirements

- An Apple Silicon Mac
- macOS 14 or later
- A Swift 6 toolchain

## Test and run from the package

```sh
cd macos-native
swift test --disable-sandbox
swift build --disable-sandbox
swift run --disable-sandbox PySolApp
```

`--disable-sandbox` is there because this package has no SwiftPM plugins. Some environments cannot start the SwiftPM sandbox at all. On a machine where the sandbox starts, the same commands work without that flag.

`swift test` runs `PySolEngineTests`. `swift build` produces the `PySolApp` executable and the `PySolEngine` library.

## Double-clickable app

```sh
cd macos-native
./scripts/build-app.sh
open PySolNative.app
```

`scripts/build-app.sh` does four things:

1. `swift build -c release --arch arm64` for `PySolApp`.
2. Packs `PySolNative.app` with `Info.plist`, `PkgInfo`, and the arm64 executable.
3. Draws `AppIcon.icns` with CoreGraphics, then `sips` and `iconutil`. The same artwork is also packed as a layered Icon Composer icon (`Assets.car`) so macOS can draw the default, dark, tinted, and clear appearances. The `.icns` remains for older systems.
4. Checks `file` and stops if the executable is not a Mach-O 64-bit `arm64` binary, or if it contains `x86_64`.

The bundle is ad-hoc signed so Finder can launch it. `PySolNative.app` is a build product and is not committed.

## Saves

While you play, the app writes `profile.json` and `current-game.json` under Application Support, in a `PySolNative` directory for the current user. The profile holds statistics, favorites, the last deal number of each game, and the interface language.

## Language

The app ships two languages: English and Brazilian Portuguese. The Game menu and the bottom of the sidebar offer System Default, English, and Português do Brasil. The choice is stored as `language` in `profile.json` (`system`, `en`, or `pt-BR`). System Default uses the first preferred language that this app supports. Any Portuguese region uses Brazilian Portuguese. Any other language uses English. Older profiles without `language` open as System Default.

## Games

220 games are playable: 173 tableau games and 47 specialty games. Each deal number always deals the same cards. Names, categories, and rule summaries are in English and Brazilian Portuguese.

Tableau families include Klondike, Gypsy, FreeCell, Spider, Yukon, Forty Thieves, Fan, Beleaguered Castle, Baker's Dozen, and Canfield. Specialty families include Pyramid, Golf, TriPeaks, Accordion, Calculation, Numerica, Montana, Terrace, Clock, Sultan, Osmosis, and Carpet. `PROGRESS.md` records the deals in each family and the variants that are still open.

## Solver

Every new game has to work with the solver. A ruleset is not finished until a fresh deal can be passed to `WinnabilitySolver` and the search returns one of three answers without crashing: winnable, unwinnable, or undetermined. A winnable answer carries a route, and playing that route with the game's own `apply` must reach a won position.

The solver does not keep a second copy of the rules. It searches one game value in place. Each step calls `solverSearchMoves()` (the game's `proposedMoves()`, unless that game has a proved shorter set), `performProposed(_:)`, and `normalizeAfterMove()`, then restores a checkpoint of the piles, the move count, the score, the round, the base rank, the won flag, and the sequence. It does not copy the whole game for every position. Face-up flips, Spider suit removal, and reserve fills belong in `performProposed` (the current games already do this) or in `normalizeAfterMove()`. The default of `normalizeAfterMove()` does nothing, and a second call must be harmless. A search that stops for time, nodes, or memory is undetermined, never unwinnable.

`everyRegisteredGameAnswersTheSolver` deals every game in `GameCatalog` and checks that contract.

Automatic mode is available for the favorite games: Klondike, FreeCell, Spider (1, 2, and 4 suits), Yukon, Russian Solitaire, TriPeaks, Pyramid, and Golf. It stays off until you turn it on. Each automatic check uses a short budget (40,000 nodes, 0.35 seconds, 40,000 table entries) and runs again after every move, undo, redo, and new deal. A check that could not determine the previous position still runs on the next one. The **Check this deal** button keeps the longer manual budget.

## Solvable deals

For those same favorites, the app can start a deal the solver has already proved winnable. The deal numbers are this port's own numbering, from `SeededRNG`, not the Python project's Klondike seed list.

`SolvableDealTool` walks deal numbers, runs `WinnabilitySolver` on each fresh deal, and records only deals it proves winnable. Undetermined and unwinnable deals are left out. The tool appends as it finds deals, resumes from the next unchecked number, and stops after a time limit or a target count:

```sh
swift run -c release --disable-sandbox SolvableDealTool --game yukon --output Resources/SolvableDeals/yukon.json --seconds 240
```

The starter lists ship in `Resources/SolvableDeals` and are copied into the app. In the app, **New Solvable Deal** starts one of those deals when the current game has at least one. Ordinary **New Deal** and typing a deal number stay as they are. When the current deal is on the list, the solver panel says the deal started solvable, and the verdict then says whether the position on the table can still be won.

The solver panel can also search for more solvable deals of the current game for a chosen number of minutes, and stop early. Deals it proves are stored in the app's own data folder, under Application Support / PySolNative / solvable-deals, and are used together with the bundled list. Nothing is uploaded. The search runs in the background and keeps what it already found if you stop it or quit.

## Layout

- `Sources/PySolEngine` — rules, deals, undo, hints, and saves
- `Sources/PySolApp` — the SwiftUI browser and table
- `Sources/SolvableDealTool` — the command-line search for deals the solver proves winnable
- `Resources/SolvableDeals` — bundled lists of those deal numbers
- `Tests/PySolEngineTests` — engine tests
- `scripts/build-app.sh` — the `.app` packager
- `PROGRESS.md` — milestone notes

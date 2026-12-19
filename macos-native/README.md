# PySol Native

Native Apple Silicon solitaire for macOS. The app is Swift 6 and SwiftUI, and it links only Apple frameworks: Foundation, SwiftUI, AppKit, CoreGraphics, and AVFoundation. It targets `arm64-apple-macos14.0`. There is no Python, Tcl/Tk, Rosetta, or third-party package.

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
3. Draws `AppIcon.icns` with CoreGraphics, then `sips` and `iconutil`.
4. Checks `file` and stops if the executable is not a Mach-O 64-bit `arm64` binary, or if it contains `x86_64`.

The bundle is ad-hoc signed so Finder can launch it. `PySolNative.app` is a build product and is not committed.

## Saves

While you play, the app writes `profile.json` and `current-game.json` under Application Support, in a `PySolNative` directory for the current user. The profile holds statistics, favorites, the last deal number of each game, and the interface language.

## Language

The app ships two languages: English and Brazilian Portuguese. The Game menu and the bottom of the sidebar offer System Default, English, and Português do Brasil. The choice is stored as `language` in `profile.json` (`system`, `en`, or `pt-BR`). System Default uses the first preferred language that this app supports. Any Portuguese region uses Brazilian Portuguese. Any other language uses English. Older profiles without `language` open as System Default.

## Games

Forty-two games are playable. The tableau set is Klondike, Klondike (Draw 3), Half Klondike, Vegas Klondike, Casino Klondike, Trigon, Thumb and Pouch, Chinaman, Whitehead, Smokey, Eastcliff, Easthaven, Westcliff, Westhaven, Gypsy, FreeCell, Relaxed FreeCell, Baker's Game, King Only Baker's Game, ForeCell, Eight Off, Seahaven Towers, Penguin, Spider (1, 2, and 4 suits), Relaxed Spider, Spiderette, Will o' the Wisp, Simple Simon, Mrs. Mop, Scorpion, Wasp, Yukon, Baker's Dozen, Forty Thieves, and Canfield. The specialty set is Pyramid, Golf, TriPeaks, Aces Up, and Accordion. Each deal number always deals the same cards.

## Layout

- `Sources/PySolEngine` — rules, deals, undo, hints, and saves
- `Sources/PySolApp` — the SwiftUI browser and table
- `Tests/PySolEngineTests` — engine tests
- `scripts/build-app.sh` — the `.app` packager
- `PROGRESS.md` — milestone notes

# PySol for Mac

> **This app is a fork of PySolFC.** The original README is preserved on the master branch: [https://github.com/notfutureself/PySolFC/blob/master/README.md](https://github.com/notfutureself/PySolFC/blob/master/README.md).

PySol is a native solitaire game for Apple Silicon. It is a Swift port of [PySolFC](https://github.com/shlomif/PySolFC) for macOS, built with SwiftUI for macOS 14 and later. It does not run the original Python program.

This port has 220 playable games. The original PySolFC collection has more than 900.

![The table, with the sidebar open on the Games tab](macos-native/Screenshots/table-and-games.png)

The sidebar has three tabs: Games, Current Game, and Settings. Games lists the collection. All games and Favorites share one switch.

![The solver side of Current Game](macos-native/Screenshots/solver.png)

## What you can do

- Play 220 games. A deal number always deals the same cards, so you can leave a game and come back to that deal.
- Keep favorites, undo and redo, ask for a hint, and look at statistics.
- Change the felt. The built-in colors are Classic Green, Royal Blue, Burgundy, and Slate. The app also has a built-in card set and a classic deck, and it can use PySolFC card sets and table tiles when it finds them.
- Use the app in English or Brazilian Portuguese.

## The solver

Current Game has two sides, Actions and Solver. The Solver checks the deal you are playing and shows only the verdict. It does not show a route, and it does not mark cards.

It has three answers:

- **Winnable.** Someone who can see every card, including cards that are face down, can win from here.
- **No solution from here.** The search finished. This position cannot be won, even with every card visible.
- **Could not determine.** The search stopped because it ran out of time or memory, or because it was cancelled. That is not a verdict that the deal is lost.

Moving a card cancels a search that is still running. Automatic checking, while you play, is offered only for games the solver can settle quickly. Right now that is Russian Solitaire. You can still check any game by hand.

When the solver has found a solution for the current position, Solver can offer **Use the solver as hint**. That option is off until you turn it on. The hint you click then follows the stored solution. The automatic hint stays the usual hint. If you leave that route, the option turns itself off, and you need to run the solver again to use it. The solver result still shows only the verdict.

## Build and run

You need an Apple Silicon Mac, macOS 14 or later, and a Swift 6 toolchain.

From `macos-native`:

```sh
swift test --disable-sandbox
swift build --disable-sandbox
swift run --disable-sandbox PySolApp
```

To build the double-clickable app:

```sh
./scripts/build-app.sh
open PySolNative.app
```

The file on disk is `PySolNative.app`. The name in the Dock, the menu bar, and the window is PySol. Saved statistics and favorites stay in Application Support, in a folder named `PySolNative`.

## Download

Download [PySol 1.0.0 for Apple Silicon](https://github.com/notfutureself/PySolFC/releases/download/v1.0.0/PySol-1.0.0-macos-arm64.zip). This is a pre-release.

Unzip it and move `PySol.app` to Applications. The app is signed only on the machine that built it, without an Apple Developer ID, and it is not notarized, so macOS blocks the first launch. Open System Settings, go to Privacy & Security, and choose Open Anyway. You can also Control-click the app and choose Open.

It runs only on a Mac with Apple Silicon, and needs macOS 14 or later.

## Credits

PySolFC lives at <https://github.com/shlomif/PySolFC>. Its homepage is <https://pysolfc.sourceforge.io/>.

The original authors, as listed in `AUTHORS.md`:

**Main Authors**

- Markus Franz Xaver Johannes Oberhumer (https://www.oberhumer.com/) — Author of PySol
- T. Kirk — Author of Ultrasol
- Skomoroh (https://sourceforge.net/u/skomoroh/profile/) — Author of PySolFC
- Brian Lenihan (https://sourceforge.net/u/brianl/profile/) — macOS package maintainer
- Shlomi Fish (https://www.shlomifish.org/) — Continued PySolFC maintenance, port to Python 3, test suite. He places all his changes under the Expat license.
- lufebe16 (https://github.com/lufebe16) — Added the Kivy toolkit and all the Android app related code and build procedures.
- Roderik Ploszek (https://github.com/Programator2) — Fixes and enhancements
- Joe R. (https://github.com/joeraz) — Many new games and continued PySolFC maintenance and development.

**Games contributors**

- Mark Andrews
- Galen Brooks <galen@nine.com>
- Andrew Csillag <drew@thecsillags.com>
- Michael Foord
- Matthew Hohlfeld <hohlfeld@cs.ucsd.edu>
- Nicola Larosa
- John Stoneham <obijohn99@aol.com>
- David Svoboda <svoboda@users.sourceforge.net>

**Enhancements**

- ghostofiht (https://github.com/ghostofiht) — Contributed a new logo design.
- Trueno font (https://fontlibrary.org/en/font/trueno) under the OFL (https://en.wikipedia.org/wiki/SIL_Open_Font_License) by Julieta Ulanovsky (http://www.zkysky.com.ar/) — used in the logo.
- Material Design Icons (https://pictogrammers.com/library/mdi/) under the Apache 2.0 license (https://www.apache.org/licenses/LICENSE-2.0) — used for many icons throughout the app.

**Translations**

- PySolFC on Weblate (https://hosted.weblate.org/projects/pysolfc/)
- Holger Schäkel <Holger@Schaekel-row.de> (de)
- Jerzy Trzeciak <artusek@wp.pl> (pl)

Classic vector playing card artwork by Byron Knoll (https://code.google.com/p/vector-playing-cards/), released into the Public Domain (CC0).

This native port was written with the help of Gael, in Grok Bot, coordinating the Grok CLI (Grok Build) coding agent, using the model grok-4.7. A person reviewed the work before each change was published. The code can still contain mistakes.

The solver in this port was written from scratch in Swift. No code was copied from Solvitaire, Dealbreaker, Freecell Solver, Black Hole Solver, or Don Woods' FreeCell solvers. Those programs, and the papers named with them, are credited in `macos-native/CREDITS.md`. PySolFC remains under the GNU General Public License, version 3 (`COPYING`).

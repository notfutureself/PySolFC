# Credits

## Original project

This app is a native port of PySolFC.

- PySolFC: https://github.com/shlomif/PySolFC
- Homepage: https://pysolfc.sourceforge.io/

The authors below are the people named in `AUTHORS.md` at the repository root, as written there.

### Main Authors

- Markus Franz Xaver Johannes Oberhumer https://www.oberhumer.com/
  - Author of PySol
- T. Kirk
  - Author of Ultrasol
- [Skomoroh](https://sourceforge.net/u/skomoroh/profile/)
  - Author of PySolFC
- [Brian Lenihan](https://sourceforge.net/u/brianl/profile/)
  - macOS package maintainer
- [Shlomi Fish](https://www.shlomifish.org/)
  - Continued PySolFC maintenance, port to python 3, test suite (Note: he places all his changes under the Expat license).
- [lufebe16](https://github.com/lufebe16)
  - Added the Kivy toolkit and all the Android app related code and build procedures.
- [Roderik Ploszek](https://github.com/Programator2)
  - Fixes and enhancements
- [Joe R.](https://github.com/joeraz)
  - Many new games and continued PySolFC maintenance and development.

### Games contributors

- Mark Andrews
- Galen Brooks <galen@nine.com>
- Andrew Csillag <drew@thecsillags.com>
- Michael Foord
- Matthew Hohlfeld <hohlfeld@cs.ucsd.edu>
- Nicola Larosa
- John Stoneham <obijohn99@aol.com>
- David Svoboda <svoboda@users.sourceforge.net>

### Enhancements

- [ghostofiht](https://github.com/ghostofiht) - Contributed a new logo design.
- [Trueno font](https://fontlibrary.org/en/font/trueno) under the [OFL](https://en.wikipedia.org/wiki/SIL_Open_Font_License) by [Julieta Ulanovsky](http://www.zkysky.com.ar/) - used in the logo.
- [Material Design Icons](https://pictogrammers.com/library/mdi/) under the [Apache 2.0](https://www.apache.org/licenses/LICENSE-2.0) - used for many icons throughout the app.

### Translations

- [PySolFC on Weblate](https://hosted.weblate.org/projects/pysolfc/)
- Holger Schäkel <Holger@Schaekel-row.de> (de)
- Jerzy Trzeciak <artusek@wp.pl> (pl)

## Classic deck

Classic vector playing card artwork by Byron Knoll (https://code.google.com/p/vector-playing-cards/), released into the Public Domain (CC0).

## Card sounds

All bundled sounds are CC0. `Resources/CREDITS.txt` is copied into the app and lists every file.

- Deck (Baralho) card sounds: Signature Sounds, Playing Card Sound Effects pack (https://signaturesounds.org/store/p/playing-card-sound-effects-free-download-cc0-wav-sample-pack-), CC0.
- Casino (Cassino) card sounds: Casino Audio by Kenney Vleugels (https://kenney.nl/assets/casino-audio), CC0. The pack's `License.txt` is kept with the bundled sounds.
- Win sounds: "Win Jingle" by FlabbyWalls (https://opengameart.org/content/win-jingle), "Classic fanfare lick" by MedicineStorm (https://opengameart.org/content/classic-fanfare-lick), and "Music Jingles" by Kenney Vleugels (https://kenney.nl/assets/music-jingles), all CC0.

The original PySolFC samples in `data/sound` are no longer bundled.

## This port

This native port was written with the help of Gael, in Grok Bot, coordinating the Grok CLI (Grok Build) coding agent, using the model grok-4.7. A person reviewed the work before each change was published. The code can still contain mistakes.

## Solver credits

The winnability solver in this app was written from scratch in Swift. No code was copied from the programs named here. They suggested the approach: search the positions a game can reach, remember positions already seen, and stop when the time or the memory runs out.

PySolFC itself remains under the GNU General Public License, version 3, as stated in `COPYING` at the repository root. That notice is unchanged.

- Charles Blake and Ian P. Gent, "The Winnability of Klondike Solitaire and Many Other Patience Games", JAIR vol. 85 (2026), the Solvitaire solver: https://www.jair.org/index.php/jair/article/view/17167
- Dealbreaker, a solver where each game is described as data, with Yukon and Russian presets: https://github.com/aceshighlabs/dealbreaker
- Shlomi Fish, Freecell Solver (fc-solve): https://fc-solve.shlomifish.org/ and Black Hole Solver: https://www.shlomifish.org/open-source/projects/black-hole-solitaire-solver/
- Don Woods' FreeCell solvers: https://fc-solve.shlomifish.org/don_woods.html
- Complexity: Longpré and McKenzie, "The complexity of Solitaire", Theoretical Computer Science (2009): https://dl.acm.org/doi/10.1016/j.tcs.2009.08.027

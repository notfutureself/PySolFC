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

### Klondike and Gypsy family — first batch

Thirteen games share the tableau engine, with the deal, build, stock, and score taken from `pysollib/games/klondike.py` and `gypsy.py`:

- Half Klondike: four-column Klondike triangle, unlimited redeals.
- Vegas Klondike: one pass, score starts at minus the deck size and pays 5 per foundation card.
- Casino Klondike: the same score, with two redeals (three passes).
- Trigon: build and move down in suit; empty columns take a King.
- Thumb and Pouch: build down in any other suit; any card fills an empty column; one pass.
- Chinaman: Thumb and Pouch, draw three, Kings fill empty columns, one redeal.
- Whitehead: face-up triangle, build down by color, only a same-suit sequence moves, any card fills an empty column, one pass.
- Smokey: Whitehead, except empty columns take a King and the waste has three passes.
- Eastcliff and Westcliff: two face-down rows and one face-up row (7 and 10 columns). Westcliff cards stay on the foundation.
- Easthaven and Westhaven: the same rows without a waste pile. The stock deals one face-up card onto every column, including an empty one.
- Gypsy: two decks, eight columns, eight foundations, Easthaven-style row deals.

English and Brazilian Portuguese names and rule summaries are in the catalog. The new category is Gypsy type / estilo Cigana.

### FreeCell and Baker's Game family

Seven games follow `pysollib/games/freecell.py` and `bakersgame.py`:

- Relaxed FreeCell: the FreeCell deal, with sequences free of the supermove limit.
- Baker's Game: the FreeCell deal, building down in suit, with the FreeCell supermove.
- King Only Baker's Game: same suit, empty columns take a King, and a sequence is at most one card longer than the empty free cells.
- ForeCell: six face-up cards on each of eight columns, four free cells filled, alternate color, Kings on empty columns, the same cell limit.
- Eight Off: six cards on eight columns, eight free cells with every other cell filled, same suit, Kings only.
- Seahaven Towers: five cards on ten columns, four free cells with the two middle cells filled, same suit, Kings only.
- Penguin: one rank is the base. Three of those cards open the foundations and the fourth is dealt. Seven columns of seven, seven empty free cells. Build down in suit, wrapping from Ace onto King. An empty column takes the rank below the base. Foundation cards stay.

### Spider family

Seven games follow `pysollib/games/spider.py`. A completed King-to-Ace run of one suit leaves the tableau.

- Spiderette: one deck, seven-column triangle, deal a row only when no column is empty.
- Will o' the Wisp: seven columns of three, the last face up, with the same row deal.
- Simple Simon: one deck, all face up, columns of 8, 8, 8, 7, 6, 5, 4, 3, 2, and 1. No stock. A descending sequence may change suit only as often as the empty columns allow, and the destination column does not count when it is empty.
- Mrs. Mop: two decks, thirteen columns of eight face-up cards, no stock. Only a same-suit sequence moves.
- Scorpion: three face-down cards on the first four columns, four face-up cards on every column, three cards left in the stock. Build down in suit. Moving a face-up card takes the cards above it. Empty columns take a King. The stock deals as far as it can, including a short row.
- Wasp: Scorpion, except any card may fill an empty column.
- Relaxed Spider: the four-suit Spider deal, and the stock deals onto an empty column.

### Upstream cardsets, table tiles, and sounds

The built-in Retina canvas cards and the four felt colors stay the zero-config default. When a PySolFC `data/` tree sits beside the repository, beside the executable, or inside the app bundle, the app also offers:

- French cardsets (`config.txt` plus `01c.png`-style PNG or GIF faces). Other deck types are skipped. A missing face falls back to the canvas card. Faces are scaled into the existing card size so the layout does not move.
- Table tiles from `data/tiles`, including `stretch/` (scale to the window) and `save-aspect/` (cover the window and keep the image's aspect ratio).
- Optional WAV samples from `data/sound` through AVFoundation: deal, waste, recycle, move, pair, drop, undo, redo, and win. A missing file stays silent.

The toolbar and the Game menu pick the cardset, the felt or tile, and the sound switch. `profile.json` stores `cardsetID`, `tableID`, and `soundEnabled`. A profile written before those keys still loads. A felt previously saved in preferences is kept when the profile still says Classic Green. A saved cardset or tile that is no longer on disk falls back to the canvas cards or the felt.

### Yukon and Russian Solitaire family

Thirty-four games follow `pysollib/games/yukon.py`. A face-up card brings every card above it. Only the grabbed card has to match the build. The sidebar, the toolbar, and the Game menu add Surprise Me / Jogo Aleatório, which opens a different registered game. Command-Shift-N does the same.

- Russian Solitaire, Odessa, Geoffrey, Queensland, Rushdike, and Russian Point build down by suit. Moosehide builds down in any other suit. Brisbane builds down by rank. Alaska builds up or down by suit, and Roslin builds up or down by alternate color. Neither wraps.
- Australian Patience, Outback Patience, Tasmanian Patience, Canberra, Raw Prawn, and Bim Bom add a waste pile. Tasmanian turns three cards with unlimited redeals. Canberra allows one redeal. Raw Prawn and Bim Bom let any card fill an empty column.
- Yukon Cells and Russian Cell add two single-card free cells. Yukonic Plague and Hawaiian keep a reserve and play only its top card.
- Double, Triple, and Quadruple Yukon, plus Double and Triple Russian Solitaire, use two, three, and four decks.
- Russian Spider, Double Russian Spider, Kiev, Dnieper, and Sevastopol remove a King-to-Ace suit. Dnieper wraps from Ace onto King. Chinese Discipline, Chinese Solitaire, and Queenie deal a row from the stock.
- Yukon Kings has no foundations. Four alternate-color columns, King down to Ace, win the deal.
- Cards placed on a Yukon foundation stay, except in the Australian group and Hawaiian, where a foundation card may move back.

### Forty Thieves and Napoleon family

Sixty-three games follow `pysollib/games/fortythieves.py`, `diplomat.py`, `sanibel.py`, and Big Forty in `klondike.py`. English and Brazilian Portuguese names and rule summaries are in the catalog.

- Josephine, Lucas, Napoleon's Square, Courtyard, Marie Rose, Malmaison, and Big Courtyard move a same-suit sequence. Busy Aces, Limited, Waning Moon, Forty and Eight, Famous Fifty, Sixty Thieves, Eighty Thieves, Express, Carnation, Thirty-Nine Steps, San Juan Hill, and Corona move one card. San Juan Hill starts the Aces on the foundations. Corona fills an empty column from the waste, and a foundation card stays.
- Streets, Maria, Emperor, Roosevelt, and Big Streets build down by alternate color, one card at a time. Number Ten, Rank and File, Number Twelve, Triple Line, and Alternation move an alternating sequence. Red and Black and Zebra build the foundations by alternate color from the Ace. Zebra and Triple Line fill from the waste, allow one redeal, and keep foundation cards in place.
- Indian, Napoleon's Folly, Midshipman, and Mumbai build down in any other suit. Napoleon's Exile, Double Rail, Single Rail, Triple Rail, Final Battle, Lady Palk, and Breakwater build by rank. Napoleon's Shoulder lets only the waste fill an empty column. Diplomat, Congress, Rows of Four, and Parliament move one rank card. Congress and Parliament fill from the waste.
- Deuces and Pluto build from the Two and wrap. Quadrangle takes its base from the next stock card and wraps. Little Forty, Waterloo, Little Napoleon, and McClellan cover the same-suit sequence moves. Squadron adds three free cells. Cascade builds by alternate color with two free cells.
- Interchange and Unlimited build down by suit onto a King. Triple Interchange uses three decks and unlimited redeals. Big Forty, Ali Baba, and Cassim are the one-deck Klondike relatives. Sanibel is the Yukon deal on ten columns, and a foundation card stays.
- One, two, three, and four decks are all in the set. Little Forty draws three and allows three redeals. Forty and Eight, Zebra, and Triple Line allow one redeal. Rows of Four allows two.

### Fan, Beleaguered Castle, and Baker's Dozen families

Twenty-nine games follow `pysollib/games/fan.py`, `beleagueredcastle.py`, `bakersdozen.py`, and the Flower Garden, King Albert, Raglan, and Brigade deals in `klondike.py`. English and Brazilian Portuguese names and rule summaries are in the catalog. New categories: Fan type / estilo Leque, Beleaguered Castle type / estilo Castelo Sitiado, and Raglan type / estilo Raglan. Baker's Dozen relatives stay in Baker's Dozen type.

- Fan, Ceiling Fan, and Scotch Patience deal seventeen piles of three and one pile of one. Fan builds down in suit, one card at a time, and an empty pile takes a King. Ceiling Fan builds by alternate color. Scotch Patience builds the foundations by alternate color, and the first card on each foundation is the Ace of that suit.
- Shamrocks builds up or down by rank, with at most three cards on a pile, and an empty pile stays empty. Shamrocks II is the same deal with Kings buried under each pile.
- La Belle Lucie, Super Flower Garden, and Trefoil redeal the tableau. La Belle Lucie builds down in suit. Super Flower Garden builds by rank. Trefoil starts the four Aces on the foundations and deals sixteen piles of three. Two redeals are allowed. The shuffle is seeded from the deal and the round, so undo and redo replay the same cards. Foundation cards stay where they are.
- Streets and Alleys, Beleaguered Castle, and Citadel build down by rank and move a sequence as long as the empty columns allow. Streets and Alleys deals 7, 7, 7, 7, 6, 6, 6, 6. Beleaguered Castle starts the Aces. Citadel plays any card that continues a foundation during the deal. Exiled Kings is the Citadel deal with Kings on empty columns and no supermove limit. Fortress builds up or down in suit on ten columns, and a foundation card may move back.
- Castles in Spain builds down by alternate color on thirteen columns of four. Good Measure buries the Kings and starts two Aces. Spanish Patience builds foundations by alternate color from a suit Ace and buries the Kings. Portuguese Solitaire takes a King on an empty column. Spanish Patience II takes any card. Vineyard builds by alternate color on the Fortress layout.
- Cruel builds down in suit, one card at a time, with the Aces already placed, and redeals without shuffling for as long as cards remain on the tableau. Relaxed Cruel moves a same-suit sequence. Martha and Stewart deal four rows, face down, face up, face down, face up, with the Aces placed. Martha builds by alternate color, and an empty column takes one card. Stewart builds one card at a time. Baker's Dozen (2 decks) is twenty-six columns of four from two decks, with the Kings buried.
- Flower Garden keeps sixteen reserve cards and builds by rank. King Albert deals the short Klondike triangle plus seven reserve cards and builds by alternate color. Raglan and Relaxed Raglan start the Aces, keep six reserve cards, and build by alternate color. Raglan moves one card. Relaxed Raglan moves a sequence. Brigade keeps thirteen reserve cards on seven columns of five.

Still open in these files: Three Shuffles and a Draw, Cromwell, Intelligence, Clover Leaf, Quads, Crescent, Forest Glade, House in the Wood, and the other fan specials; Chessboard, Bastion, Castles End, Zerline, and the other castle specials; Royal Family, Indefatigable, Perseverance, Unusual, Ripple Fan, Wildflower, Gloucestershire, Queen Victoria, Stonewall, and Jane.

### Canfield and pairing families

Twenty-seven games follow `pysollib/games/canfield.py`, `pyramid.py`, `golf.py`, `montecarlo.py`, `pushpin.py`, and `threepeaks.py`. English and Brazilian Portuguese names and rule summaries are in the catalog. The original Canfield, Pyramid, Golf, TriPeaks, and Accordion deals stay as they were. Categories already in the catalog cover the new games: Canfield type / estilo Canfield, Pairing type / estilo Emparelhar, Golf type / estilo Golf, and Accordion type / estilo Acordeão.

- Superior Canfield keeps the thirteen-card reserve face up and does not fill an empty column from it. Rainbow builds down in any suit, draws one, and allows one pass. Storehouse starts the Twos and builds down in suit, wrapping from Ace onto King. Chameleon uses three columns and a twelve-card reserve. American Toad uses two decks, eight columns, and a twenty-card face-up reserve, building down in suit. Acme starts the Aces, moves one card, and does not wrap. Demon uses two decks and a forty-card reserve, and a partial alternating sequence may move. Rainfall draws one card with three passes. Double Canfield uses two decks and five columns. Variegated Canfield starts the Aces, keeps the reserve face up, and does not wrap.
- Relaxed Pyramid wins when the pyramid is empty, even if the stock or the waste still holds cards. Giza deals eight reserves of three face-up cards and has no stock. Apophis deals one card onto each of three reserves and may turn those reserves back onto the stock twice.
- Elevens pairs cards that sum to 11 and parks one Jack, one Queen, and one King. Tens pairs cards that sum to 10 and parks four cards of one court rank. Fourteen deals twelve piles and pairs cards that sum to 14. Monte Carlo pairs equal ranks that share a side or a corner, then closes the gaps.
- Relaxed Golf lets a King meet an Ace. Dead King Golf never plays a King. Double Golf uses two decks, nine columns of seven. TriPeaks Open deals the same peaks with every card face up.
- Black Hole starts on the Ace of diamonds and plays one rank up or down, wrapping, from seventeen piles of three. All in a Row starts on any rank from thirteen piles of four.
- Relaxed Accordion moves one or three places in either direction. 23 Skidoo moves two or three places to the left and finishes with two cards. Accordion (2 Decks) uses the classic leftward move with two decks. Royal Marriage removes the card between two neighbors of the same suit or rank, or the two cards between a matching pair, and the Queen and King of hearts are dealt first and last.

Still open in these files: Eagle Wing, Gate, Little Gate, Doorway, Minerva, Munger, Mystique, Duke, Skippy, Canfield Rush, Casino Canfield, Beehive, Lafayette, Club, Candike, Triple Canfield, Quadruple Canfield, The Plot, and the other Canfield specials; the scored Three Peaks variants and the other pairing specials that are not in this batch.

### Calculation and Numerica families

Six games follow `pysollib/games/calculation.py` and `numerica.py`. English and Brazilian Portuguese names and rule summaries are in the catalog. New categories: Calculation type / estilo Cálculo and Numerica type / estilo Numerica.

- Calculation starts an Ace, a Two, a Three, and a Four. The foundations build up by any suit in steps of one, two, three, and four, wrapping after the King. Hopscotch uses the Ace, Two, Three, and Four of Clubs as those bases. Imaginary Thirteen uses two decks and eight steps, from the Ace through the Eight.
- Numerica is Sir Tommy. Four foundations build up from the Ace by any suit. Lady Betty uses six holding piles and builds each foundation in suit. Numerica (2 Decks) has eight foundations and six holding piles.
- A holding pile takes one waste card and does not build on another pile. The waste holds one card, so the stock deals only when the waste is empty. There is no redeal.

Still open in these files: Betsy Ross, One234, Senior Wrangler, S Patience, Appreciate, Frog, Fly, Gnat, Gloaming, and the other Numerica specials.

### Montana family

Five games follow `pysollib/games/montana.py`. English and Brazilian Portuguese names and rule summaries are in the catalog. New category: Montana type / estilo Montana.

- Montana, also called Gaps, removes the Aces and leaves four spaces in four rows of thirteen. A space at the start of a row takes a Two. Any other space takes the next rank of the same suit. Spaces and Station use the same deal. Spaces chooses the four redeal gaps among the broken cards. Station keeps the gap at the end of each row.
- Blue Moon and Red Moon use four rows of fourteen and build from the Ace. Blue Moon moves the Aces to the start of each row after the deal. Red Moon deals the Aces there and leaves the second place empty.
- Two redeals are allowed. The shuffle is seeded from the deal and the round, so undo replays the same cards.

Still open in this file: Galary, Free Parking, Jungle, Spaces and Aces, Paganini, Spoilt, Double Montana, and the other Montana specials.

### Terrace family

Four games follow `pysollib/games/terrace.py`. English and Brazilian Portuguese names and rule summaries are in the catalog. New category: Terrace type / estilo Terraço.

- Terrace uses two decks, eleven reserve cards, and one card on each of the first four of nine columns. The first card played from a column sets the foundation rank and must match that foundation's suit. Foundations then build up by alternate color, wrapping. Columns build down by alternate color, one card at a time. Empty columns and an empty waste fill by themselves. The reserve plays only onto the foundations.
- Queen of Italy does not fill empty columns, and a foundation card may move back.
- General's Patience keeps thirteen reserve cards and builds the foundations in suit.
- Big Terrace uses four decks, nineteen reserve cards, and eleven columns.

Still open in this file: Blondes and Brunettes, Falling Star, Signora, Madame, Wood, and the other Terrace specials.

### Clock, Sultan, Osmosis, and Carpet families

Ten games follow `pysollib/games/grandfathersclock.py`, `sultan.py`, `osmosis.py`, and the Carpet deal in `royalcotillion.py`. English and Brazilian Portuguese names and rule summaries are in the catalog. New categories: Clock type / estilo Relógio, Sultan type / estilo Sultão, Osmosis type / estilo Osmose, and Carpet type / estilo Tapete.

- Grandfather's Clock deals twelve clock cards, from the Two of Spades through the King of Diamonds, and eight columns of five. Columns build down by rank in any suit, one card at a time, and do not wrap. Each clock pile builds up in suit and wraps.
- Clock deals thirteen piles of four face-down cards and turns the center card. That card goes under the pile of the same rank, and the new top of that pile is turned. Relaxed Clock allows one extra turn when the center shows a King and the dial has stopped. The game is won when every card is face up.
- Sultan and Sultan + use two decks. The Kings and the Ace of Hearts start the foundations. The center King of Hearts does not build. The other foundations build up in suit and wrap from King to Ace. Sultan has six reserves, and Sultan + has eight. Draw one card. The waste may be turned twice.
- Osmium starts one foundation with the first card of the stock. A shorter foundation copies the rank of the longest foundation at that depth. Osmium II deals the rows face up. Osmosis and Peek chain each foundation to the ranks of the one before it. Osmosis and Peek draw three cards. Redeals are unlimited. Peek deals the rows face up.
- Carpet starts the Aces, deals twenty single cards, and builds up in suit. An empty place takes one card from the waste or from another place. There is no redeal.

Still open in these files: Dial, Hemispheres, Big Ben, German Clock, Open Osmium, Open Peek, British Constitution, and the other sultan and osmosis specials.

### Card readability and the Classic deck

- Vector cards draw a suit on the same line as the top-left rank, in the top-right corner, and the same mark turned around in the bottom-left. A tableau fan leaves 24 points of each card, which hides the suit printed under the rank. The corner suit stays inside that strip, so spades stay distinct from clubs and hearts from diamonds.
- The cardset menu adds Classic / Clássico next to the canvas cards and any discovered PySolFC cardsets. `profile.json` stores `cardsetID` as `classic`. The faces are the public-domain PNGs in `Resources/ClassicDeck`. Lookup checks the app bundle's `Resources/ClassicDeck` first, then `macos-native/Resources/ClassicDeck`.
- Each classic face is drawn inside a rounded white frame with a hairline border. The table shadow is the same one used for the other cards. A face-up card covered by the next card in a vertical cascade keeps a small suit in the top-right of that frame. The exposed card is the artwork alone. Face-down cards keep the canvas back.
- `scripts/build-app.sh` copies `Resources/ClassicDeck` into `PySolNative.app/Contents/Resources/ClassicDeck` and refuses a bundle that does not contain all 52 images.

### Table scale

Card size, gaps, margins, and cascade offsets are one scale of the 86×120 design card. The scale is the largest factor that fits the opening layout into the current table width and height, keeping the card aspect ratio. A growing cascade keeps that scale and scrolls if it no longer fits, so a move does not resize every card. Below a 54-point card the table stops shrinking and scrolls. Resize and full screen only change the scale. The deal stays put.

Closing the sidebar grows that scale with the column, because the column width changes on every frame. Opening it used to slide the still-wide column under the window edge and snap the cards smaller only after the slide. The table now uses the width of the column that is still inside the window for that slide, so the cards shrink with the sidebar and the right-hand column stays on screen. Closing, resizing, and full screen keep the width SwiftUI proposes.

Double Russian Solitaire, measured from the design layout: a 950×700 point table (about 1900×1400 pixels at 2×) uses 81×113 point cards, and all ten columns fit. A 1450×900 point table (about 2900 pixels wide at 2×) uses 124×172 point cards. The same factor scales Klondike, Spider, Pyramid, TriPeaks, Clock, Accordion, Montana, and Royal Marriage.

### Table feel — stock click, free drag, and flight order

- Clicking the stock or an empty talon deals on that tap. The table no longer uses a double-tap recognizer, which held every single click for the system double-click interval. A second tap on any other card still auto-moves; that wait now lives in the model.
- `SolitaireGame.canPickUp` decides which face-up card or run may be lifted, including a run that currently has nowhere to go. Pickup follows each pile's own rules (tableau runs, Yukon suffixes, FreeCell sequences, free Pyramid and TriPeaks cards, Accordion row cards, Golf tops, Terrace sources). An illegal drop animates home and does not change the position. A legal drop settles into the destination. Click, double-click, dealing, undo, and redo still fly across the table.
- A card or stack that is flying or settling draws above every other pile.

### Sidebar search and table pictures

- The sidebar search field is part of the game list. Clicking the table left that field as the keyboard focus, so H was typed into the search instead of showing a hint. A query with no matches replaced the list with the empty state, which removed the field. The typed text stayed in effect, the list was gone, and Surprise Me and Favorites sat in the middle of the sidebar. The list now stays in place, including when nothing matches, so the field and the clear button stay usable. A click outside a text field, including a click on the table, leaves the search or the deal field. H and Space then reach the Game menu. While the search field itself is focused, those keys still type.
- `save-aspect/Dark_Forest.jpg` is 1920×1209 pixels (1440×906.75 points). It was drawn with aspect-fit, so a table taller than the photo, such as 950×700, kept green felt bands above and below. Save-aspect images now scale up until they cover the table and stay centered, clipped to the table, in a window, in full screen, and after a resize. Stretch images scale to the table's exact size. Repeating tiles still tile across the whole table. The felt color remains underneath and shows only when no picture is selected.

### Interface round

- A card or run that is being dragged draws above every other card, including one that is still flying from the previous move. The drag uses its own stacking band. Cards that were already in the air stay in the flight band until the drag is released, so the hand does not jump when the raise timer ends. Dropping or snapping back settles the order. A run keeps its own order.
- A table message, including "Nothing to finish automatically.", a hint, "Deal from the stock.", and "No moves.", fades out after about six seconds. A move, a deal, or a new game clears it at once, and clears the hint highlight with it.
- Moves, time, pass, and score are spread across the open toolbar gap. The action buttons stay on the trailing edge. On a narrow window the toolbar's overflow menu holds the buttons that no longer fit.
- Surprise Me and Favorites are the same width, the same height, and the same alignment.
- The language picker is gone from the sidebar. The Game menu still switches System Default, English, and Português, and the choice stays in `profile.json`.

### Drag, clock, win card, and a way back

- While a card or run is held, the place it came from keeps showing the card underneath, or the empty outline, including a foundation suit and a free-cell mark. The drag is a copy. The original view stays put so the gesture is not cancelled. Places that were already empty stay drawn.
- The win card is an opaque light panel with dark title and detail text, so green felt and picture tables do not show through it.
- The timer pauses while the app is in the background or the game window is not the key window, and resumes without resetting the elapsed time. A finished game or a replay does not advance.
- A legal drop target is outlined in orange. Selection stays yellow, and a hint stays light blue.
- The game name is a leading toolbar label, and it stays the full string. Moves, time, pass, and score use the space after it. The action buttons stay on the trailing edge. On a very narrow window the score labels join the overflow menu so the name can stay whole.
- Surprise Me, and choosing another game, parks the current deal in `previous-game.json`. Back, in the toolbar and the Game menu, restores that deal, including its cards, undo stack, and elapsed time. A switched-to game with no moves is not recorded as a loss. A parked deal that a second switch displaces is recorded with the usual rule: a win stays a win, and a deal that has moves and was not won is a loss.

### Toolbar ink and motion

- An enabled toolbar icon is the label color, solid black on a light toolbar, before the pointer arrives and after it leaves. A disabled icon is the disabled-control color laid over the window, so it stays gray. The toolbar's hover plate is unchanged. The old symbol was a template image: the toolbar drew it faint gray, turned it black under the pointer, and then left that black in place. The glyph is now a bitmap drawn over the system symbol, which keeps the item's size.
- A card flight eases in and out over 0.52s, the settle into a slot over 0.36s, and a table message or the win card fades over 0.50s. None of those curves bounce, and none is shorter than the spring it replaced. Auto-complete still pauses 0.38s between steps, so the next card starts while the last one is arriving.
- Opening and closing the sidebar is sampled from the window's display link, on the same frames as the slide, instead of a 60Hz timer that fell between frames. The newest width is applied on the next turn, one frame later. The fitted cards do not start a second animation, so they follow the sidebar's own curve instead of lagging it and catching up at the end.

### Toolbar seam, the game window, hints, and card motion

- With the sidebar open, the detail titlebar material started 2 points inside the sidebar, at a narrow width (220), the usual width (250), and a wide width (320). The same pass moves that material and the short titlebar seam onto the sidebar's right edge. The split-view divider is left where the system put it. A closed sidebar has no edge to follow, and the titlebar is one full-width piece. A later layout pass keeps the correction.
- Command-W closes the window and leaves the app running. The Dock, Window → Show Game (Command-Shift-0), and Command-N while no window is open bring that same window back. The deal, the undo stack, and the elapsed time stay in the app model. Command-N still deals a new game while the window is open.
- There is no idle timer that starts a hint. The orange ring is the legal place for the card that is already selected. A click waits through the system double-click interval before that selection, so the ring shows up a fraction of a second later. Dragging selects immediately. A requested hint fades out after about six seconds; that timer clears the hint. The border that kept blinking after a drop is the fade of a card that the layout stops drawing once another card covers it.
- Automatic hints stay on unless the player turns them off. The choice is in the toolbar and the Game menu, in English and Portuguese, and it is stored in the profile. Off hides the orange destination ring. The Hint button and H still show the light-blue hint. The yellow selection ring stays, so a click can still mark the card.
- Card motion defaults to Fade, the opacity the table already used. Dry overlap keeps a covered card fully drawn until the card moving onto it has covered it, for the same 0.70s the flight layer is held. Flight, settle, and fade durations are unchanged. The choice is stored in the profile and listed with the other settings in both languages.

### Latest verification

- `swift test --disable-sandbox`: passed, 146 tests, 0 failures (Swift Testing). The engine suite is 108 tests, about 13.3 seconds, and `PySolAppTests` adds 38 tests. SwiftPM's sandbox cannot start in this environment, so the command includes `--disable-sandbox`. Layout bounds and game-switching tests cover every registered game. `PickupTests` covers the lift rules above. `classicDeckNamesEveryFrenchCard` checks that all 52 Classic deck filenames map to a rank and suit and are on disk. `TableScaleTests` checks that a larger table uses larger cards, a narrow table fits every column, the aspect ratio and cascade offsets stay proportional, and specialty layouts scale with the design. It also checks that an opening sidebar uses the still-visible column width, that the width keeps following the visible column after the frame catches up, and that closing or resizing keeps the proposed width. The toolbar bitmap is black when the control can be used and gray when it cannot. A save-aspect image covers a 950×700, a wide, and a tall table without leaving a gap, and a rendered Dark Forest has no felt at the top edge while Wood still repeats. A click on the table leaves search editing; a click in the search field does not. `InterfaceRoundTests` checks the drag band, opening-layout z, the six-second table message, and the toolbar and sidebar frames in English and Portuguese, including a long game name. `DragAndReturnTests` checks the card under a drag, the empty outline, the clock, the orange drop target, the win card colors, and returning to the parked deal. `WindowAndMotionTests` checks the toolbar seam at 220, 250, and 320 points and with the sidebar closed, that the last window does not quit the app, that Command-N deals only while a window is open, that a dry overlap keeps the covered card and a fade does not, and that automatic hints default on, round-trip through the profile, and still leave a requested hint in place.
- `swift build --disable-sandbox`: succeeded. The debug `PySolApp` binary is a Mach-O 64-bit executable `arm64`.
- `./scripts/build-app.sh`: succeeded. The release executable inside `PySolNative.app` is a non-fat Mach-O 64-bit executable `arm64`, with no `x86_64` slice. `lipo -info` reports only `arm64`. `Contents/Resources/ClassicDeck` contains the same 52 PNGs as `Resources/ClassicDeck`.
- 220 games registered (173 tableau games and 47 specialty games).

## Backlog

Port the remaining PySolFC families, one tested batch at a time. Still open inside the families already started: the rest of `klondike.py`, `gypsy.py`, `freecell.py`, `bakersgame.py`, `spider.py`, `yukon.py`, `fortythieves.py`, `fan.py`, `beleagueredcastle.py`, `bakersdozen.py`, `canfield.py`, `pyramid.py`, `golf.py`, `threepeaks.py`, `calculation.py`, `numerica.py`, `montana.py`, `terrace.py`, `grandfathersclock.py`, `sultan.py`, `osmosis.py`, and `royalcotillion.py` (Thoughtful, Double Klondike, Double FreeCell, Black Widow, Ten Across, Abacus, Octave, Carre Napoleon, the braid Napoleon games, and the specials listed above).

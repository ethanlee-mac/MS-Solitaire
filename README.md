# MS-Solitaire

[한국어](README.ko.md)

A native macOS solitaire app with six Microsoft Solitaire Collection games and the same core rules.
Built with Swift 6, SwiftUI `Canvas`, and SwiftPM. No third-party runtime.
All deals, challenges, and collections are generated locally — no Microsoft assets, accounts, or online services.

**Links:** [Landing page](https://ethanlee-mac.github.io/MS-Solitaire/) · [GitHub repository](https://github.com/ethanlee-mac/MS-Solitaire) · [Releases](https://github.com/ethanlee-mac/MS-Solitaire/releases)

## Screenshots

![MS-Solitaire Klondike game](docs/landing/play.png)

| Board | Settings — appearance preview | Help — rules & shortcuts | App icon |
|---|---|---|---|
| ![Board](docs/landing/board.png) | ![Settings](docs/landing/settings.png) | ![How to Play](docs/landing/help.png) | ![Icon](docs/landing/icon.png) |

Settings shows a live 224×164 preview of the selected table, card face (Atelier Modern by default, plus Classic and Letterpress vertical/horizontal), and card back, alongside Reset All Data.
How to Play covers all six games, shortcuts, and links to the GitHub repository and releases. The static landing page is live at
[ethanlee-mac.github.io/MS-Solitaire](https://ethanlee-mac.github.io/MS-Solitaire/) (source: `docs/index.html`)
and supports English and Korean.

## Games

| Game | Difficulty | Rules |
|---|---|---|
| Klondike | Normal (draw 1) · Hard (draw 3) | Draw one or three, unlimited redeals, standard scoring |
| FreeCell | Normal | Four free cells, supermove, eight columns |
| Spider | Normal (1 suit) · Hard (2) · Expert (4) | One, two, or four suits, five stock deals, K→A runs |
| Pyramid | Normal | Pairs sum to 13, kings alone, three stock passes |
| TriPeaks | Easy | Three peaks, one stock pass, king–ace wrap, streak scoring |
| Yukon | Hard | Seven columns, move face-up runs onto rank +1 opposite color, no stock |

The same difficulty badge appears in the top bar, the game-switch menu, Settings, Statistics, and How to Play.

## Daily Challenges & Star Club

Each day every game gets a freshly generated deal with three goals and three stars, saved once so it stays
the same for the rest of the day and across relaunches until data is reset. One ranked attempt per game is
recorded; replays are practice. A separate **Today's Event** is generated each day with its own game,
rules, and title. Stars feed the **Star Club**, which unlocks three more tables,
three more card backs, and 18 badges across 20 levels. Past level 20, every 50 stars raises
an **Honor rank I–X**, adding royal/ember tables, laurel/aurora card backs, and a Hall of Fame badge.

**Today's extras** sit on top of the daily deal:

- **Treasure** — three gold-framed cards per game (generated once from stored seeds). Get all three
  to a foundation or off the table for one star. Six per day at most.
- **Missions** — three action goals for today (win two games, clear without undo, score 2,000, …).
  Clear all three for one star.
- **Twist** — one restriction on today's daily challenges: no undo, no hints, a 12-minute limit,
  or a clean sheet. Win under it for one star.

A day now holds up to **29 stars**: 18 daily + 3 event + 6 treasure + 1 mission + 1 twist.
Treasure, missions, and twists only count for today's date.

## Collections

**Collections** are challenge sets inside the Star Club: five game collections (eight
deals each) and sixteen mixed collections (five deals each), for **120 challenges** in total.
Each challenge's deal, options, and goals come from a stored random seed chosen within the
verified pool. Every challenge has three goals — beat the deal for its **crown**, and each goal you meet
adds a **star**. Challenges are replayable and keep your best result. Mixed collections
unlock as your Star Club level rises.

## Adventure: climb, weekly, season, album, puzzles

**Adventure** (⌘J) adds longer-term goals on top of the daily loop:

- **Endless climb** — a five-game relay (Klondike → FreeCell → Spider → Pyramid → TriPeaks) with
  three lives, two undos and one hint per stage. Five wins raises the lap and ramps difficulty
  (Klondike draw 3 from lap 3, Spider 2 suits from lap 2 and 4 from lap 5). After each win, pick
  one of three relics from six types to stack bonuses. A daily climb generated from a stored
  seed and best-score records are kept in `climb.json`.
- **Weekly expedition** — a Monday–Sunday relay across the five games with two lives. Win a stage
  for a star; clear all five to open a chest worth 1–3 stars. The week's order and stages are
  generated once from stored seeds using verified collection deals, so no week is unwinnable.
- **Season track** — daily, event, and weekly stars in the month earn XP. Six tiers (40–550 XP)
  grant 2–6 bonus stars once each, and a new month lets you claim again.
- **Card album** — every win unlocks one of 52 cards in a stored random order. Complete a suit for a star, and all 52 for
  three more.
- **Puzzle lab** — three deals per game that change each week (Monday–Sunday); each slot picks
  from eight audited verified seeds, with a par move count. Win within par without hints for all three
  stars; the best result is kept.
- **Game rank** — 0/3/8/15/30/50 wins for six ranks from Rookie to Legend, shown in Statistics.

Weekly, season, album, and puzzle stars all count toward the Star Club.

## Quality of Life

Restart the same deal without reshuffling (⌘R), return straight to the collection or daily list you
came from, undo/redo up to 50 steps (⌘Z / ⇧⌘Z), auto-move safe cards to the foundations, and
auto-clear a winnable endgame (Yukon rearranges tableau cards to finish). Both auto options are on by
default and can be turned off in **Settings > Play**; **Auto Finish (⇧⌘F)** runs it once on demand.
The window resizes from 960×680 upward with the board scaled uniformly (up to 1.5×), and cards, piles,
and controls expose localized VoiceOver labels and hints.

## Build

```sh
./build.sh test        # rules tests (headless)
./build.sh selftest    # UI/state self-test (headless)
./build.sh bench       # layout/render/encode, memory, cold-start timings (headless)
./build.sh build       # debug build
./build.sh package     # release bundle → ~/Applications/MS-Solitaire.app
./build.sh run         # launch the installed app
```

Requires macOS 14+ and Xcode command line tools.

## Status

v1.1.1 — rule-audit fixes: undo and redo now preserve a monotonic move counter (`movesMade`), so the HUD,
records, move-limit goals, puzzle pars, and saved games can no longer be gamed by undoing moves; stock draws
are counted too. Reviving after a Climb loss now breaks the flawless bonus, and the week's three puzzles of
the same game get distinct seeds. Rules tests 58/58, headless self-test 1581/1581 (`--bench`: Spider 104-card
board 0.70ms, memory 77.7MB).

v1.1.0 — Atelier Modern card design: a new fourth card face becomes the default while saved `face` values
stay respected (Classic, Letterpress vertical/horizontal remain selectable). Atelier uses ivory three-stop paper,
hairline edges, 13.5pt New York serif indices (Georgia Bold fallback), reduced pips, and symbolic two-tone court
cards on a brass-edged panel, all baked through the 3x `CGImage` cache. The global polish pass adds brass selection,
cobalt hints with white halos and dashed arrows, thinner rounded slots, one drag-shadow layer, and muted palettes
with restrained patterns for all eight card backs. Rules tests 57/57, headless self-test 1557/1557, 62 reference
screenshots (`--bench`: Spider 104-card board 0.74ms, memory 94.4MB).

v1.0.0 — verified seed pools of 50+ deals for every game variant (including four-suit Spider), a resizable
window (minimum 960×680, uniform board scaling up to 1.5×, default 1080×760), localized VoiceOver card/board
labels and hints, and a single keyboard-shortcut map (⌘1–⌘6 game switch, ⇧⌘Z redo, ⇧⌘F auto finish). Also
includes 50-step undo with redo and `lastMove` restoration, immediate `content.json` reset flush with retry,
UTC content-key dates, legacy best-score/time preservation, consolidated atomic `saveAll()`, and manual auto
finish. Rules tests 57/57, headless self-test 1328/1328, 56 reference screenshots (`--bench`: Spider 104-card
board 2.66ms, memory 70.4MB).

v0.9.4 — random content seeds with immutable saves: every deal, daily challenge, event, treasure, mission,
twist, collection, weekly expedition, album order, puzzle, and daily climb is generated once from a random
seed in the verified pool and saved in `content.json` (`ContentBook`), so a created game never changes across
relaunches. **Reset All Data** now erases everything including `content.json` and regenerates today's and
this week's content from scratch with new random seeds. Rules tests 55/55, headless self-test 1192/1192,
54 reference screenshots (`--bench`: Spider 104-card board 0.72ms, memory 76.8MB).

v0.9.3 — card art overhaul and appearance controls: three selectable card faces (**Classic** default,
**Letterpress vertical**, **Letterpress horizontal**) and eight patterned card backs (including laurel and aurora),
with a 224×164 live preview in Settings → Appearance. Letterpress uses ivory paper, a gold hairline frame, Georgia
Bold serif indices, and symbolic court cards (K/Q/J). Card faces are pre-rendered as 3x `CGImage` bitmaps
(`CardFaceImage`) so a live-canvas vector tiling glitch can no longer break pips (5♠ center pip). **Reset All Data**
in Settings → Data erases settings, all progress, the current game, and saved JSON/corrupt backups to return to a
fresh install. Rules tests 55/55, headless self-test 1158/1158, 54 reference screenshots (`--bench`: Spider 104-card
board 0.70ms, memory 98.4MB).

v0.9.2 — full refactoring: documentation synced with the source, rule fixes (Spider stock guard and empty-column
auto-move, TriPeaks end-state guard, Yukon hint reverse-move), snapshot validation with corrupted-JSON quarantine,
undo refusal after a timeout defeat, single-undo auto-move cleanup, card-face path and catalog caches, and
`--bench` memory/cold-start measurements.

v0.9.1 — the bottom Adventure button and ⌘J now always open the Adventure sheet (Weekly tab), even while a
collection is active. The top “now playing” chip still returns to the current challenge.

v0.9.0 — Golf is gone and the app now ships six games. The puzzle lab grows to a weekly-rotating 18 puzzles
(six games × three, Yukon included), mixed collections gain eight more sets (21 collections, 120 challenges),
Spider no longer loses early while a tableau move remains, and undo on the defeat screen works regardless of
the climb budget. Settings and How to Play link to the GitHub repository, and a static landing page with
English/Korean switching lives in `docs/index.html`.

v0.8.2 — the top bar now shows the adventure you are playing (weekly, puzzle, climb, daily, event, or collection)
as a compact chip. Clicking it returns to that list, and a paused climb resumes its next stage; the bottom
Adventure button and ⌘J do the same. Yukon hints outline the whole run being moved and draw a dotted arrow
to its destination, and the daily screen fits its header, date chips, and six game rows into a 720pt window.

v0.7.9 — sheets now fit small windows: their height follows the window (or screen) and long content scrolls, so the
daily, collections, adventure, and help sheets are no longer cut off. Spades and clubs are filled as one path with
multiple subpaths instead of a boolean union, and the club stem is slightly flared, removing the hairline seam and
the 1px white hole that appeared at some display scales.

v0.7.8 — the clock now starts with your first move, not when the deal appears. Merely looking at the board no
longer costs time, timers with a time-limit twist also count from that first move, and undo does not pause the
clock. A restored game keeps running only if it already had a move.

v0.7.7 — the retry list now keeps only today's daily/event practice (ranked records are locked) and counts only
challenges that can still improve: collections, puzzles, and the weekly expedition. Clearing one (win with all goals,
or restart the weekly run) removes it from the list, so it no longer grows without bound. The list reads only today's
records (374 → 59 items in real data) and scrolls lazily. On the daily screen, the top bar is today's six games and
each row's seven bars are that game's last seven days.

The difficulty badge in the top bar opens a picker (Klondike draw 1 / draw 3, Spider 1 / 2 / 4 suits)
with the current difficulty checked and a confirmation before replacing a deal in progress; the Game menu has the
same choices. Statistics break Klondike and Spider into difficulty rows,
with a summary by Easy / Normal / Hard / Expert, recorded from the options of the game you actually played.
A card that was only covered (the next card under the waste top, or under a pyramid card) now
appears exactly where it sits, with no fake slide from the stock; cards that are merely hidden in a pile no
longer fade out. Revealed cards in Klondike and Pyramid no longer look like a card being dealt or turned over.
Diamonds are drawn as real rhombi (they used to collapse into circles) and every suit shape is
pre-flattened into fine polylines, so no hairline gap can appear along a curved pip edge in the live window,
with a retry list that keeps today's practice only and clears collections, puzzles, and the weekly run when resolved,
plus failed/partial status on the calendar, today's header, collection rows, and puzzle tiles,
all six games playable with base difficulty badges in the top bar, game menu, settings, stats, and help,
plus difficulty badges (Easy/Normal/Hard/Expert) across collections, daily challenges, and events,
daily challenges with a date picker (the 1st of the month two months ago through today) that keeps the date you are playing,
a rotating daily event,
**today's treasure** (three gold-framed cards per game, one star per completed set),
**today's missions** (three action goals, one star for all three),
**today's twist** (no undo, no hints, a 12-minute limit, or a clean sheet on daily challenges),
**adventure** (weekly expedition with two lives and a 1–3 star chest, a six-tier monthly season track,
a 52-card album, a weekly-rotating 18-puzzle par lab, and six game ranks),
the Star Club (20 levels, honor I–X, 8 tables, 8 card backs, 18 badges),
collections (5 game + 16 mixed, 120 challenges with every seed verified winnable),
restart-the-same-deal, return-to-challenge-list, auto-move/auto-clear, an active-adventure chip that returns to the run in progress, card animations, and synthesized sound effects.
The packaged app installs to `~/Applications/MS-Solitaire.app` (v1.1.1, build 46).

## Install

```sh
./build.sh package
open ~/Applications/MS-Solitaire.app
```

## Data

- Settings, stats, daily/event results, collection results, climb/weekly/season/album/puzzle progress, badges, content seeds (`content.json`), and the current game: `~/Library/Application Support/MS-Solitaire/`
- Log: `~/Library/Logs/MS-Solitaire.log`

## Docs

- [Design](docs/DESIGN.md)
- [Card design v2 plan](docs/plans/PLAN_card-design-v2_20261230.md)
- [Plan v0.7](docs/plans/PLAN_v0.7_macos.md) · [v0.6](docs/plans/PLAN_v0.6_macos.md)
- [TODO](docs/TODO.md)

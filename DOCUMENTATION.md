# Habit Arena — System Architecture & Complete Build Documentation

> **November 25, 2026:** the web app's pages, `run.sh` and `menubar.py`, and the Xcode iPhone app are archived (`archive/README.md`). The Mac app is the app; the phone runs the Scriptable scripts (`docs/PHONE.md`). Python tests: `python3 -m unittest discover tests`. This build log below keeps its history as it was.

> **Theme:** dark art deco: navy, gold, and teal for live energy  
> **Status:** Swift Mac app (November 22, 2026): `apple/` holds a native Mac app on a Swift engine that matches Python table for table. It builds, and 40 screenshots of every page and moment were reviewed. It opens your data read-only until the switch (decision 14). The web app stays the writer until you switch with `apple/tools/writer.py`. 192/192 Python tests passing  
> **Architecture:** Zero-dependency, local-first, append-only event sourcing + SQLite  

---

## Table of Contents
- [The public page](#the-public-page-december-1-2026)
- [The Still Pool: the Well Keeper's cave](#the-still-pool-the-well-keepers-cave-november-30-2026)
- [Rank revamp: LP from focused minutes, rank scales, skill-tree gates](#rank-revamp-lp-from-focused-minutes-rank-scales-skill-tree-gates-november-25-2026)
- [Break themes: ten scenes, ten sounds, a free break](#break-themes-ten-scenes-ten-sounds-a-free-break-november-24-2026)
- [Algorithm research and build plan](#algorithm-research-and-build-plan-november-23-2026)
- [The menu bar works in place, a new Dock tile, and app sounds as sound effects](#the-menu-bar-works-in-place-a-new-dock-tile-and-app-sounds-as-sound-effects-november-23-2026)
- [The new logo](#the-new-logo-november-23-2026)
- [Switch day: the Mac app writes, the web app is retired](#switch-day-the-mac-app-writes-the-web-app-is-retired-november-23-2026)
- [The server answers only its own pages](#the-server-answers-only-its-own-pages-november-23-2026)
- [Backups every hour](#backups-every-hour-november-23-2026)
- [Swift Mac app](#swift-mac-app-november-22-2026)
- [UI pass U3: the League match screen](#ui-pass-u3-the-league-match-screen-november-22-2026)
- [UI pass U2: the match timer](#ui-pass-u2-the-match-timer-november-21-2026)
- [UI pass U1: motion, Recall, Codex, match length](#ui-pass-u1-motion-recall-codex-match-length)
- [Revision 6: A permanent home (data, backup, engine contract)](#revision-6-a-permanent-home-data-backup-engine-contract)
- [Revision 5: Rewards (Embers and the Wishlist)](#revision-5-rewards-embers-and-the-wishlist)
- [Revision 4: The campaign (season content for 2027 to 2036)](#revision-4-the-campaign-season-content-for-2027-to-2036)
- [Revision 3: Undo and the Day-by-Day Schedule](#revision-3-undo-and-the-day-by-day-schedule)
0. [Revision 2: What Changed and Why](#0-revision-2-what-changed-and-why)
1. [Project Overview & Philosophy](#1-project-overview--philosophy)
2. [Key File Paths](#2-key-file-paths)
3. [Full Summary of What Was Built (Stages 1 – 10)](#3-full-summary-of-what-was-built-stages-1--10)
4. [Directory & File Map](#4-directory--file-map)
5. [The Core Mechanics (Scoring, Streaks, Vitality)](#5-the-core-mechanics-scoring-streaks-vitality)
6. [iPhone & iCloud Sync (Section 4n)](#6-iphone--icloud-sync-section-4n)
7. [How to Run the Application](#7-how-to-run-the-application)
8. [Automated Test Suite & Verification](#8-automated-test-suite--verification)

---

## The public page (December 1, 2026)

Will asked for a GitHub front page that shows the app and the work, with a download, and for a check that nothing private or secret is in the repo.

- **`README.md`** is rewritten for the app as it is now: a match from start to finish, Champions and ranks, breaks, the Sanctum, seasons, rewards and wellbeing, planning, the Codex, the Mac extras and the phone scripts. It adds Download (a zipped app on GitHub Releases) and Build from source (with Git LFS, and how to fetch only the files the app needs).
- **Screenshots:** 24 pictures in `docs/images/`, drawn by `./build.sh shots` from the demo data, then resized and saved without metadata.
- **Social preview:** `apple/Art/logo.py` now says "A native Mac app, built in Swift." (the Xcode iPhone app is archived), and `docs/images/social-preview.png` is drawn again from its SVG.
- **`docs/RELEASE.md`:** how to build, package (with the open-source licenses) and publish a release.
- **First launch on a new Mac:** an empty data folder with no lock file now makes the Mac app the writer (`claimWriterLockIfNew` in `EventWriter.swift`, three new tests in `SwitchTests.swift`). Before, a downloaded copy opened read-only and pointed to the retired web app. A folder that already has events keeps its writer until `apple/tools/writer.py` changes it.
- **License:** the code is MIT (`LICENSE`). The art, music, story, name and logo stay reserved (`ASSETS.md`).
- **Checks:** a scan of every file in all 530 commits found no keys, tokens or passwords. The event logs in `contract/` and `apple/tools/cases/` are made up, and no picture carries location data. The Python tests pass (361), and every link and picture in the README points to a file in the repo.

## The Still Pool: the Well Keeper's cave (November 30, 2026)

Will asked for on-device insights (Apple's FoundationModels framework) shown as a place in the game, not as a chat or a list. The Mac app's Still Pool page is a painted cave that fills the window. Click the Well Keeper and her stone falls into the pool; Apple's on-device model reads the app's own count of the last 4 weeks, and the reading comes up out of the water. SPEC section 4x has the rules; `docs/STILL_POOL.md` has the plan and what was built.

- **The app counts, the Keeper explains.** `Planning/Insider.swift` (ArenaCore) counts at most 12 facts. The model (`apple/HabitArena/Insider/InsiderModel.swift`, guided generation with counts from `config/rules.json`) only names patterns and advises. Each item must cite facts of the right kind, or it is dropped.
- **The reading in the world.** Golden lanterns rise for what works (round: the summary; tall: a peak window; small: a strength). Storms turn under the water for what gets in the way (forming, full with lightning, breaking once its fix is a quest). Lotus lanterns on the stream are next steps; releasing one makes a quest. Big Ideas are lanterns in the pool by the altar. `Planning/StillPool.swift` (pure, tested) decides what is in the cave; nothing about it is stored.
- **The art** comes from an image AI: 15 pictures made with the prompts in `docs/STILL_POOL_PROMPTS.md`, cut and sized by `apple/tools/stillpool/build.py` into `apple/Art/StillPool/` (`docs/STILL_POOL_PIPELINE.md`). The code never paints the scene; it places the pieces (`scene.json`) and moves them: ripples (a Metal shader), koi, lightning, the stone's fall, dust, mist, parallax (`apple/HabitArena/StillPool/`).
- **Checks:** `./build.sh shots` (the pool in every state and window shape), `./build.sh poolframes` (the moving scene as frames), `./build.sh pooltest` (the real window: keys, clicks, a live reading, CPU), `./build.sh insidershots` (the live model). Demo data only.

## Rank revamp: LP from focused minutes, rank scales, skill-tree gates (November 25, 2026)

Will asked for a rank that rewards more progress in a session, tells how much work and mastery a skill has (Iron to Gold: practice; above Gold: grind; the last three: obsession), and uses the skill tree. Research notes are in the Obsidian vault (`Habit Arena/Rank Research/`); the design is `docs/RANK_REVAMP.md` (section 15 says how it was built).

- **Rank LP** (`core/scoring.py` `session_lp`, `RankMath` in Swift): 1 LP per focused minute up to 90 minutes, half from 90 to 180, times the result (Shipped 1.75, Progress 1, Stuck 0.5), times 1.25 with a stretch goal set at the start. Bonuses: first win 10, weekly goal 60, Balanced Week 40, node 30/90/240 by size, Clash Victory 100. The daily focus limit cuts minutes, not whole matches.
- **Two streams** (`core/ledger.py`): every ledger row has rank `points` and `reward_points`. Reward points keep the old values and drive Embers, the account level, the Balance meter and the Balanced Week check, so none of them moved.
- **Rank scales** (`rank.presets` in `config/rules.json`): Light, Standard, Intense, as hours a week to end a season in each tier; `core/curve_check.py --apply` turns them into LP lines. Vitality keeps the old table.
- **Gates** (`core/proof.py`, `ReadModels/Proof.swift`): Platinum needs a finished branch, Diamond two, Master 75% of the tree, Grandmaster 90%, Challenger all of it, plus one node finished this season from Platinum up. A held rank shows the tier below at division I and banks the LP. No tree: Gold I at most.
- **Decay and the rested pool**: Diamond and up, after 14 idle days, 60 LP a day down to Diamond IV; the lost LP comes back as a bonus on later matches.
- **Mastery** to M15 (10,000 hours). **Season reset** caps are tier lines on each scale (Emerald IV, Gold IV on January 1).
- **Screens**: rank scale in the Champion form, node sizes (form and a Size menu on each node), a stretch goal on Match Found (S) and "I hit my stretch goal" on the result sheet with each outcome's LP for this match, a partly filled next mark, the gate line with banked LP, a Rested chip, the LP time left today, and a one-time Today card with each Champion's old and new rank.
- **Data safety**: the event log is never changed. Schema 6 (Swift `swift-2`) rebuilds the cache from the log, and now keeps the frozen recaps and `meta` through a schema change (before, a version change dropped them). New event fields are optional; old events get the defaults.
- **Checks**: `tests/test_rank_revamp.py` (34 tests), `RankRevampTests.swift` (6), the `rank-revamp` commands script (presets, sizes, stretch goals, the knee, a gate, decay and the comeback, through both engines), parity on every contract case and the real log copy, and fuzz. The demo (`tools/demo_rank_revamp.py`, demo_version 2) shows each scale and two trees.

## Break themes: ten scenes, ten sounds, a free break (November 24, 2026)

Will asked for an overnight project: nine more full-screen break scenes like the petals, ten calm sounds that can run a whole break without a seam (no more white noise), a shuffle, and a way to take a break any time. Design: `docs/BREAK_THEMES.md`. Evidence: `docs/BREAK_RESEARCH.md`. Rules: SPEC 4v.

- **Ten themes**, each a scene and its own sound: Petals at dusk, Shore at sunset, Night rain, Aurora, Fireflies, Deep blue, Desert stars, Koi pond, Campfire, First snow. The scenes are drawn in code (`apple/HabitArena/Overlays/BreakScenes.swift`): slow motion, soft light, fractal ridges, one element on a 10-second breathing cycle.
- **The shuffle** (`ThemeShuffle`): like a deck of cards, every theme once before any repeats, and a new round never starts with the one just shown. Settings > Break screen keeps one scene or turns single scenes off.
- **The sound** (`ArenaSound/Ambience/`): original music made while it plays (felt piano, electric piano, pads, strings, cello, organ, harp, guitar, koto, glass, bowls, a breathy recorder, a hummed voice) over a quiet nature layer (waves, rain, a stream, a fire, crickets, birds, the deep, desert insects, lake ice, an owl). It never loops. It plays as normal audio, Will's choice. The old white-noise wind is gone.
- **Free break**: "Take a break" for 5, 10, 15 or 20 minutes from the menu bar panel, its right-click menu, or the Match menu. No points, nothing logged.
- **The music has a form** (second pass, the same night; Will asked for more melody, structure and layers): each piece is a rondo, A B A C B A. A 5-minute break hears the opening, a second part from 2:30 with its own progression and melody, and the opening's return; a 20-minute one the whole round, with a quiet interlude in the middle. Melodies are built on motifs that are stated, answered, varied and brought back with their part; each phrase arches like a player's. New voices: a cello line under the petals, a slow piano tune on the shore, the aurora's voice singing, a cello tune in the deep, firefly bells, and when the opening returns a second voice answers the melody. A small gesture leads into each new part (a harp glissando, a koto glissando, a guitar strum). Nothing rubs against the harmony (checked by `tools/ambience_scores.py`). Each break closes on its piece's home chord, and the music picks up where the break is after Esc or the sound switch.
- **Third pass** (the same night, before dawn): more depth in the scenes (deep koi smaller and soft, with shadows that fall farther the nearer a fish swims to the surface; real dunes lit from the moon's side, with sand blowing off their brinks; fireflies and snowflakes close to the eye, out of focus; the aurora's lake mirroring the mountains; smoke over the campfire; the wet sand mirroring the sun). Every scene now breathes on a 10-second cycle, and no scene's brightest area passes 85% white (`tools/scene_light.py`). The line under the break timer takes a light from its scene. Sound: the snow opens with a celesta flake instead of near silence; the campfire's crackles and the deep's bubbles can be heard (they sat 31 to 33 dB under the music); the rain sits further under the electric piano; after Esc the music goes on exactly as it would have, every layer in its place (it used to build itself up again); the koi pond and the desert, levelled on those thin pick-up minutes, were 2 to 3 dB louder than the rest and now match (all ten within 0.4 dB). Fixes: the scenes no longer jump at once at midnight UTC (4 PM here); a change of audio output during a break can no longer crash the app; a free break that ends out of sight ends by itself, so "Take a break" comes back to the menus; a break's end notice no longer arrives in the middle of the next match; pine trees stand on their slopes.
- **Fourth pass** (the same night, near dawn): the skylines measured (`tools/scene_fractal.py`: the fractal dimension of each scene's land and trees, box-counted; silhouettes near 1.3 drew the most frontal alpha in Hägerhäll et al. 2008). A bare ridge measures about 1.0 on screen, so the depth came from trees: a spruce line on the aurora's near shore, mirrored in the lake (1.16 to 1.30); a paler far tree line behind the campfire's pines (1.09 to 1.17); a far reef in the water's blue behind the deep's rocks, and the farther jellyfish fainter (1.03 to 1.08); far wooded hills behind the fireflies' meadow, paler toward the sky (1.09 to 1.14). Sound: the bed of every theme (pads, strings, organ) breathes with the scene's light, swelling and settling every 10 seconds on the wall clock (`AmbienceStream.breath`; music phrased at a 10-second period drew heart rhythms into step with it, Bernardi et al. 2009); the shore's waves break in step with the wave on the screen; now and then a campfire log pops, heard as a flurry of crackles and seen as a puff of sparks at the same moment (`FirePops`, on the scene's clock); the night rain is seen falling beyond the glass, heavier and lighter with the shower you hear (`RainShower`); in the first snow, a pine sheds snow from a branch when and where you hear it slide (`BranchSnow`); the petals' wind chimes ring more while the gusts blow (`PetalWind`); the deep's bubbles rise from their vents as you hear them (`DeepBubbles`). `tools/ambience_loudness.py` also gives LUFS: the break music averages -23.8 LUFS, about 8 LU under Apple Music's -16; LUFS and the A-weighted level disagree on the deep and the snow by up to 2.9 LU, so the levels stay A-weighted until heard. Fixes: the break screen's sound button showed "on" while the app's sound was off; a free break's Done in the menu bar was off in shadow mode; a fresh break's first notes (lost for an hour after the pick-up fix); after a break was picked up past 4 PM (midnight UTC), the rain and the petals' wind on the screen fell out of step with their sound (both now repeat each day, as the pops do); after an output change (AirPods in or out) the music ran up to 3 seconds off the picture for the rest of the break (it now begins again where the break is).
- **Painted scenes** (branch break-scenes-v2, the same day): Will's painted art for the ten themes, cut into layers and moved in the app (`apple/HabitArena/Overlays/PaintedScenes.swift`); the drawn scenes stay as the fallback. How the art is made, what moves, and how to check it: `docs/BREAK_PAINT.md`.
- **Fifth pass, great music** (November 24, evening; Will: "make GREAT music, that also gives a calming feeling", with Zelda, Ghibli and Spirit Blossom in mind, a violin, nostalgia, and what TikTok editors know about sound and picture). Research in `docs/BREAK_MUSIC_RESEARCH.md`: pleasure from a clear pattern and a well-placed surprise (Cheung et al. 2019); tears from leaning notes and harmony falling by fifths to home, chills from new voices (Sloboda 1991); Hisaishi's long melodies over the relative minor and major; Breath of the Wild's sparse phrases and silences; Spirit Blossom's East Asian instruments and solo violin; nostalgia as joy and sadness at once; the violin and the erhu; slowed + reverb; cutting to the beat. One intention page per scene, written before its score (`docs/BREAK_SCORES.md`). The pieces now sing written themes (`Phrase`, a plan per part, `Composer.sing`) instead of motifs made from the seed, with rests between; a solo violin (`Voice.violin`: a bowed string through a violin's body, its vibrato growing into long notes, slides like an erhu's where marked, muted in the rain and the deep) is the new voice in every piece; a plucked violin blinks with the fireflies. The fireflies became a slow waltz with an ocarina; the night rain is slower, in a longer room; the petals', rain's and fireflies' second parts gained harmony falling by fifths or the borrowed minor fourth. The music answers the screen: the shore's foam notes on the waves, the petals' violin with the gusts, the rain's melodies softer in a heavy shower, a celesta after the snow slides off a branch, a glint as a shooting star crosses the desert sky (`Score.align`; the stars now come from `ShootingStars`, shared by the picture and the sound). `tools/break_themes.py` checks the themes against their chords. Levelled again over 1:00 to 3:00 and 5:30 to 6:30 (one minute alone depends on which phrases fall in it): all ten within 0.5 dB, the violin softened where it stood out. Later the same evening: a breath before each phrase's last note; the accompaniment lighter under a theme; the opening's first notes once in the petals' and rain's interludes; the violin's tone following the bow, and the cello bowed the same way with its own body; a soft surprise in each return of the opening, one borrowed chord (mostly the minor fourth) in the first cycle without a theme; a second duet for the deep, the calf leading when B returns; plucked strings damped at a chord change they would ring on into and rub against (none in the 20-minute check now); and a fresh break's melodies come in over its first 1.2 seconds while the bed and nature take 4, so the first notes are heard.
- **Checks**: `./build.sh soundtest` (45 tests), `python3 tools/break_themes.py` (every written phrase against its chords), `./build.sh ambience` (WAVs and levels; 20-minute runs minute by minute; each theme's 20-minute score as a table, drawn by `tools/ambience_scores.py`), `./build.sh breakshots` (each scene at three moments and on an upright screen, and the free break's checks), `python3 tools/scene_light.py apple/build-output/breakshots` (the 85% rule), `python3 tools/scene_fractal.py` (each skyline's fractal dimension), `python3 tools/ambience_loudness.py apple/build-output/ambience` (the themes' loudness, A-weighted and in LUFS, and each nature under its music), `python3 tools/break_preview.py apple/build-output` (one page to see and hear all ten).

## Algorithm research and build plan (November 23, 2026)

Will asked what new algorithms would make the app better. A deep research run looked at 32 ideas (streak repair, a weekly-goal forecast, a habit meter, a focus load model, planning-bias correction, learned prime hours, records, deadline forecasts and more), with the evidence for each. It is in `docs/ALGORITHM_RESEARCH.md`. The build plan in `docs/ALGORITHM_PLAN.md` maps them onto the code: four stages (F, A, B, C), the exact math, the files, the events and rules, the tests, and 7 decisions for Will. Nothing is built yet.

## The menu bar works in place, a new Dock tile, and app sounds as sound effects (November 23, 2026)

Will's notes: starting a match from the menu bar brought the app forward and took him out of the app he was working in; the Dock's match ring was bigger than the icon; and an app sound could pull his AirPods away from his iPhone, pausing his music.

- **The menu bar never brings the app forward.** Start match has the energy check in the panel (Low, Medium, High; Medium each time the panel opens; Low is the 10-minute warm-up), and each Champion shows its minutes at that energy. One click starts the match (`AppModel.quickMatch`): no Match Found screen, no window. Finish shows Shipped, Progress and Stuck in the match card. The result (Victory and the LP, a promotion, Undo) shows in the panel, and Continue offers the break there. Start break runs the break in the panel and the Dock. Only Back to match, Show break and Open Habit Arena bring the app forward. The Dock menu works the same way (a Champion, then the energy).
- **The break screen gives the keyboard back.** When it closes (Escape, Done), the app you were in comes back to the front, not Habit Arena's window. Not when you already went to another app or another window.
- **The Dock tile** (`apple/HabitArena/MenuBar/DockTile.swift`) draws inside the icon's own 824 square, so it is never bigger than the icon. In the middle: the minutes left, in Cinzel (the seconds in the last minute). Around them: a ring that fills clockwise in the Champion's color, a small star riding its tip, and four beads that light at each quarter. Grey when paused, petal pink for a break. When the time is up, the ring closes in gold and the logo's star comes back. Drawn with Core Graphics, and drawn again only when the picture changes. The shot `dock-tiles` shows every state at 128, 64 and 40 px beside the icon.
- **Sounds play as Mac sound effects** (System Sound Services, which Apple asks apps to use for chimes, WWDC23 "Enhance your app's audio experience with AirPods"). The app opens no audio device of its own. Sounds go to the output picked under System Settings, Sound, "Play sound effects through", at the Alert volume, and the Mac treats them as sound effects, not media. The break wind plays the same way: 4-second pieces cut from one endless wind, each fading in over the second the one before fades out. To be confirmed on Will's Mac with AirPods. If they still switch, set the AirPods to connect to this Mac "When Last Connected to This Mac" (System Settings, the AirPods' page).
- **No read-only words left.** The Settings window's Data tab no longer says "Read-only until you switch". Its "Saves actions" line shows only on the way back (if the web app writes again), the one case where this app only reads.
- **Shots:** a shots run never opens the live window (`defaultLaunchBehavior(.suppressed)`, and `-ApplePersistenceIgnoreState`); every drawing is made offscreen. In b313, b314 and b318 the live window fell into an AppKit layout loop while its page changed ten times a second.
- **Install:** `./build.sh install` waits until the old copy has quit, tells Launch Services about the new one, tries the open again if macOS answers error -600, and then says `== running`, or that the app stopped at launch, with the crash reason from its crash report.

## The new logo (November 23, 2026)

Will picked the design: a four-point star (a compass rose) inside a ring broken at the four compass points, with a bead in each break and small points and dots on the diagonals. It replaces the shield and diamond.

- **One source:** `apple/Art/logo.py` draws it as exact geometry and writes every file. Run `python3 apple/Art/logo.py` after any change (needs `rsvg-convert`).
- **Two levels of detail.** The full mark is for 64 px and up. The small mark (ring, beads and star only, with a thicker ring and a wider star) is for the menu bar and the 16 and 32 px Mac icons, where the diagonal points and dots would blur.
- **App icons:** gold metal on navy with faint art deco rays. The star's points are lit half and half, like a classic compass rose, and a teal gem sits at the center. The Mac icon keeps the earlier template: an 824 rounded square on a 1024 canvas with a soft shadow. The iPhone icon is a full square without transparency.
- **Menu bar:** `MenuBarIcon.drawCrest` draws the small mark in code as a template image, with the same numbers as `logo.py`. The resting picture (used in the screenshots) has a hollow star.
- **Sidebar:** `LogoMark` (`HabitArena/Art/GameArt.swift`) draws the full mark next to the name, in the season's golds, with the star's points lit half and half. It replaces the shield outline.
- **iPhone first screen:** the `AppLogo` picture (the icon as a rounded tile) replaces the shield symbol in `SetupView`.
- **GitHub:** `docs/images/logo.png` at the top of the README, and `docs/images/social-preview.png` (1280 x 640) to upload under the repo's Settings, Social preview.
- **Not changed:** the retired web app's `static/icon.svg`, and `ShieldShape`, which Champion sigils still use.

## Switch day: the Mac app writes, the web app is retired (November 23, 2026)

Asked by Will: everything on the Mac app now; keep the web app but retire it; a backup every night that makes sure everything is current. Reference: docs/DATA_AND_BACKUP.md, section 8, and docs/RECOVERY.md.

**The Mac app is the writer.**
- Will made the switch on the morning of November 23 with one command, `python3 apple/tools/writer.py swift` (it makes a backup first, then writes `events/.writer`). One shadow day was on record (November 22); the plan asked for 7.
- `./build.sh preflight` ran the same day, after the switch: every event of the real log through both engines, 89 engine tests, every command script, 20 random scripts, and a Release build. All passed but one line: the real log now holds pause events, which only the Mac app writes, so Swift had a `match_pauses` row that Python cannot have. Python skips those events and reads the finished match's `duration_minutes`, so the points stay the same.
- **Parity after the switch** (`apple/tools/parity.py`): a log with Swift-only events (`match_paused`, `match_resumed`, `mood_logged`) may fill the Swift-only fields; the run says so and compares everything else. A log without them must still leave those fields empty. Tests: `tests/test_parity_tool.py` (6).
- **Backups in Swift** (`Backups.swift`): the same schedule as Python. `BackupPlan.keep` is `keep_plan`, `ensureBackup` is `ensure_backup`, and both apps share `data/backup_state.json`. The Mac app checks every 10 minutes; a backup is made at most once every `backup.every_minutes`, when the log changed. `backup.weekly_*` are gone from `rules.json`. Tests: `BackupScheduleTests.swift` (13).
- **Settings → Data** in the Mac app: the new backup schedule, every kept backup in the restore list, and a new row, "Nightly check".

**The nightly check** (`core/nightly.py`, `tools/nightly.py`, 19 tests).
- One job at 03:30 (a missed run happens at wake): `data` copies the event files to the private data repo and pushes; `drill` restores the copies and compares the numbers; `backup` checks that the newest iCloud backup keeps up; `code` pushes commits that are not on GitHub.
- It never forces a push and never commits for you. Uncommitted work is counted in the report.
- It uses the daily history copy's launch agent, so "Copy now" in Settings starts the whole check. Turn it on once: `python3 tools/nightly.py install`.
- Why it is needed now: the web app used to run the daily copy from its hourly housekeeping. With the web app retired, only the launch agent does.

**The web app is retired, not removed.**
- No new features from switch day on. (The tag `python-final` marks the switch tools, November 22; the Python fixes made after it are in the current code.) `./run.sh` still starts it; with the Mac app as the writer it opens read-only and says so.
- Python stays as the answer key (contract, parity, command scripts) and as the home of the tools: `tools/nightly.py`, `tools/history.py`, `tools/storage.py`, `apple/tools/`.
- The way back: quit the Mac app, `python3 apple/tools/writer.py python`, `./run.sh`. Both apps write the same lines, so nothing is lost in either direction.

## The server answers only its own pages (November 23, 2026)

A check before the code went public. Any web page you visit can send a request to `http://localhost:8080`. Before this change a hostile page could have logged events or changed settings while the app ran.

- `server.py`, `request_allowed()`: two header checks before any answer, pages and API alike.
  - **Host:** without `--lan`, only `localhost`, `127.0.0.1` and `[::1]`. A foreign name pointed at this Mac gets 403.
  - **Origin:** when the browser sends one, it must match the host. A request from another site gets 403 and writes nothing.
- Shortcuts, `curl` and `menubar.py` send no Origin, so they work as before.
- `--lan` still lets any device on the network in. Use it only on a network you trust.
- **Tests:** `tests/test_request_guard.py` (9 tests), with a live server.

## Backups every hour (November 23, 2026)

Asked by Will: back up to iCloud more often, keep it simple, keep it safe. Reference: docs/DATA_AND_BACKUP.md, section 7.

- **Before:** one backup every 7 days, the newest 12 kept. A lost Mac could cost up to a week of restore points.
- **Now** (`core/backup.py`): a backup is due when the newest is `backup.every_minutes` (60) old and the event log changed. Kept: every backup from the last 24 hours, the newest of each day for 30 days, the newest of each week for 12 weeks (`keep_plan`). The newest always stays.
- **Checked:** each backup is written under a temporary name, read back, and counted before it takes its place (`_reads_back`). Older backups are removed only after that check.
- **How the app knows the log changed:** `data/backup_state.json` (local, rebuilt freely) holds the size of each event file at the last backup. Event files only grow, so any new event changes a size.
- **Housekeeping** (`server.py`) now checks every `every_minutes` instead of every hour.
- **Settings → Data** shows the new schedule and lists every kept backup for restore (before: the newest 12).
- **Tests:** `tests/test_backup_schedule.py` (20 tests): the keep plan, when a backup is due, thinning on disk, the check.
- **Swift app:** ported the same day (`Backups.swift`, `BackupScheduleTests.swift`); see the next section up.

## Swift Mac app (November 22, 2026)

The plan in `docs/SWIFT_TRANSITION.md` (path C): one shared Swift engine, Python as the answer key, then a native Mac app. Everything lives in `apple/`, apart from the web app, which did not change.

| Part | What | Status |
|------|------|--------|
| Engine | `apple/HabitArenaKit` (ArenaCore): replay, ledger, scoring, streaks, guards, schedule, every read model and command, undo and redo | All 28 tables equal to Python on 6 contract cases and on the real log; 11 command scripts and 30 random ones equal |
| Mac app | `apple/HabitArena`: SwiftUI, macOS 26, built with XcodeGen | Builds with no warnings; 40 screenshots reviewed |
| Words | Every word comes from `locales/en.json`; Mac-only words are in its `mac` section | A key check runs before each build |

**How it stayed safe until switch day.** Your real data opened read-only (shadow mode): the Swift app shows it but never writes. To try writes, use a dev folder (Settings window, or `--demo`). Python stays the only writer until you make the switch (decision 14). `./build.sh events` copies your event log read-only for the parity check.

**What it adds on the Mac.**
- A menu bar item: the flame and your daily streak; during a match, the time left. Click it for Start match, Up next, care buttons, and Capture.
- Capture from any app with Option+Cmd+K (a Spotlight-like panel).
- The Dock icon shows the match while it runs (redesigned November 23: the time left, inside the icon's own square); right-click it to start a match or log care.
- Liquid Glass toolbar, SF Symbols, Swift Charts (hover a bar to read it), and the Arena, Victory, Recall and stories drawn natively.
- `habitarena://start?champion=ID` starts a match (for an NFC desk tag or a Shortcut). Notifications are off until you turn them on.

**Commands.** In `apple/`: `./build.sh verify` (engine tests, parity, command scripts), `./build.sh app` (build), `./build.sh shots` (draw every page and moment to `build-output/shots/`), `./build.sh run` (build and open).

**Fixed in the screenshot review.** The app hung at launch: a clock in the menu bar label redrew in a loop and the app grew to 38 GB. The label now reads a once-a-second clock. Also: a dark square around the 4th stage crystal; the Champion profile now has the web's Deadlines, Mastery path, season names and Vitality body; the unlock timeline, milestones and Stats heatmap fill their rows. A shots run now writes `boot.txt` (each launch step) and, if it hangs, `sample.txt` (where it is stuck), then stops by itself.

**System features (P11).** These run only when the Mac app is the writer:
- iCloud: the app syncs when the iPhone file changes, and on Sync now. `summary.json` follows every change, byte for byte the same as Python's.
- Backups: weekly at launch and every hour; Back up now, the list, and Restore (a safety backup first).
- The daily history copy: Settings shows its status; Copy now asks its launch agent to run.
- Trello: the app fetches your In Progress cards; the engine turns them into quests.
- The Shortcuts app gets 5 actions: Start Match, Finish Match, Log Care, Quick Capture, Get Status. Open the app once first.
- One-time checks on your Mac (screen, iCloud, other apps): `apple/CHECKS.md`.

**The writer lock.** The file `events/.writer` names the one app that may write: `{"app": "python"}` or `{"app": "swift"}`. No file means Python. The other app opens read-only; the web app answers a write with "Read-only: the other app is active." (HTTP 409).

**Switch steps** (decision 14, `docs/SWIFT_TRANSITION.md` section 9):
1. Shadow run: each day for 7 days, run `cd ~/Developer/habit-arena/apple && ./build.sh events && ./build.sh parity`. Each run must print PARITY PASSED.
2. Stop the web server.
3. Run `python3 apple/tools/writer.py swift`. It makes a backup first, then gives the lock to the Mac app.
4. Open the Mac app. The first time it writes, it copies the frozen Season Recaps and Year Wrapped from Python's database once.
5. To go back: quit the Mac app and run `python3 apple/tools/writer.py python`. `writer.py` alone shows who writes now.

## UI pass U3: the League match screen (November 22, 2026)

### U3b: Will's notes (November 22, 2026)

- **Stage icons:** a crystal that grows. 1 crystal, 2 crystals, 3 crystals with a spark, then the 4th: a crowned cluster of 5 on a base, with a halo and 3 sparks. Quartz points stand on a ground line, so they read as crystals, not leaves. Two other directions (ember to sun, rank chevrons) were drawn and set aside.
- **No fill inside a slot.** The dial already shows time. Connectors between slots light up only when the stage before is done.
- **Each stage glows its own way, building up:** stage 1 breathes slowly; stage 2 adds a band of light across the crystal; stage 3 adds a spark circling the slot; the 4th waits with a slow gold pulse, then while charging an aura breathes, a ring of light turns, the halo flows, and sparks twinkle (faster in the last minute). Done stages keep a steady glow, each brighter than the one before. The full match: the 4th grows to 1.5x, a diamond ring flies out, and the aura bursts.
- **Background:** the hex grid is gone (it looked like League, not like this app). The slow-turning rays stay.
- **Buttons:** back to the app's own design (End match outlined, Finish now gold). Hover: a slow band of light crosses, the edge glows in the Champion's color, and the glow keeps breathing while the pointer stays; a press sinks and bursts from the point pressed. The arena pins the dark gold values, so the buttons look the same in any app theme.


Will picked a mix of prototype A (the round dial) and C (the ability row), kept as simple as U2, with League type and big moments only at a win and at each step.

- **One rule borrowed from the look of League of Legends' client:** gold metal frames the information; magic is the information. The frame, ticks, and text stay gold and cream for every Champion. The magic takes the Champion's own color.
- **Champion color:** `magicPalette(color)` in `art.js` turns the Champion color into 4 steps (deep, mid, bright, pale) at fixed OKLab lightness, so every color glows equally. The arena gets them as `--m-*` CSS variables: the ring, its glow, the head, the trail, the room light, the win pill, the stage row, the banner, and the Finish button. A Champion with no color, or the old default gold, gets teal. Tested in `tests/arena_check.mjs` (brightness on the dark room, hue stays within 25 degrees).
- **The dial:** a gold frame with a dark channel; the magic flows clockwise with a crystal head and a smoky trail (3 trails that grow to 72 degrees). The win diamond sits on the frame at `match.min_win_minutes`; 4 gems at the quarters light up as the magic passes. The arena is always dark (a focus room), whatever the app theme.
- **Stages (no letters):** 4 slots, one per quarter; the 4th is bigger and double framed. `stageStates(progress)` gives done, charge, or lock (see U3b for the icons and glows).
- **Moments** (only on a live change; reopening the arena or waking the Mac shows the new state without a replay):
  - Each quarter: the slot flares, the ring ripples, a short line replaces the quest for 2.3 s ("A quarter done", "Halfway there", "Last quarter · the big one is charging"), and a soft chime plays.
  - The win (10 min): a full-width "Win secured" banner for 2.7 s, the win diamond bursts, the ring flares, the chime plays, and End match becomes the magic Finish now button.
  - The last minute: the clock turns bright gold, the magic runs hotter.
  - The full match: the 4th stage fires, the room fills with the Champion's light, a burst at the top, a "Full match" banner, the promotion chime; the outcome opens 2.4 s later.
- **Type:** Cinzel for the clock, Champion name, quest, and banner.
- **Announcements** live in a layer on `<body>` (`arenaFx`), so a redraw of the arena never cuts one short; CSS hides them when the arena is not on screen. `morph.js` keeps the moment classes (`flare`, `burst`, `ripple`, `fullmatch`, `announcing`).
- **Reduce Motion:** banners and lines still appear (they fade), but breathing, turning, bursts, flares, and the room wash are off.
- Fix found while testing: Chrome draws gradient text too big on a moving layer, so the arena clock's digits now drop in by position instead of by transform.

## UI pass U2: the match timer (November 21, 2026)

- The ring sweeps smoothly (drawn every frame from the clock, so it is right after the Mac sleeps) with a glowing head and a short trail.
- The 60 ticks light up as the match runs; the newest one flares.
- A diamond on the ring marks where the match starts to count as a win (`match.min_win_minutes`); it turns teal when reached, and a pill under the clock says "Counts as a win at 10 min", then "14 min of focus".
- Digits roll in when they change; the colon breathes; a soft ripple runs out from the ring at each quarter and when the match starts to count.
- The core and the background glow breathe slowly; the rays turn once every 6 minutes. In the last minute the clock warms to bright gold.
- The sidebar pill shows a thin gold progress line.
- Fix: the Hide button and the story close button sit in their corner again (U1 had given every button `position: relative`).
- Reduce Motion turns the breathing, turning and per-frame sweep off (the ring then moves once a second).

## UI pass U1: motion, Recall, Codex, match length

*November 21, 2026. One commit on `revision-2`, between D1 and D2.*

| Will asked | What changed | Where |
| :-- | :-- | :-- |
| Smoother motion everywhere | Pages no longer redraw from scratch on every update. `morph()` changes only what differs, so a pressed button stays on the page, bars slide to their new width, numbers in `.num` count to their new value, new items fade in, and drawn charts stay when their data is the same. A new page is still drawn fresh and plays its entrance. `?fresh=1` in the address turns morph off (to compare). | `static/js/morph.js`; `renderView`, rail, nav, and tab bar in `main.js`; same-overlay updates in `overlays.js`; `keepChart` in `charts.js` |
| Fluid button presses | Press is quick (70 ms down), release springs back (380 ms, small overshoot). Each kind sinks by its own amount (`--press`): buttons .965, cards .985, icons and checkboxes .88. Toggles and progress fills glide. | `app.css` section 17 |
| Codex hard to read on a laptop | The cause: Season chapter rows used the class `.chapter`, which also styles Codex pages, so Codex text was squeezed into a narrow centered card. Rows are now `.chap-row`. A duplicate `.two-col` rule was also removed. Codex pages got a "Chapter N of M" line, a 68-character measure, more line height, and Previous / Next links at the bottom. | `views/season.js`, `views/codex.js`, `app.css` |
| Recall time in the tab title | A running break now lives outside the overlay (`store.ui.recall`, saved in the browser). Hide (or Esc) keeps it running: the sidebar shows a green pill, the tab shows "04:28 · Recall break", and both turn gold at the end with the chime. Skip ends it; a new match ends it too. The dial is a ring that fills. | `overlays.js` (`recallState`, `tickRecall`), `main.js` (`recallPill`, `titleFor`), `actions.js` |
| High and Medium gave the same length | That was the old SPEC (energy only changed the Low offer). Will chose: Medium = the Champion's length; High = 2x, rounded to 5 minutes, at most 90. Each button shows its minutes. LP does not grow with length. | `config/rules.json` (`energy_length`, `long_match_max_minutes`), `core/scoring.py` (`match_minutes`), `server.py`, `overlays.js` (`energyMinutes`), SPEC 4e item 5, Codex "Matches, Breaks, and Outcomes" |
| Look for related issues | Chart hover lines: an inline stroke kept every day line visible on the line chart; now only the one under the pointer shows. `button.chapter` hover rules pointed at the old class. | `charts.js`, `app.css` |

Test added: `TestMatchLength` in `tests/test_api_flow.py` (25 → 50 for High, 60 → 90 cap, 95 stays 95).

## Revision 6: A permanent home (data, backup, engine contract)

**In one sentence:** the event log moves out of the code folder to Apple's app-data folder, iCloud Drive carries it between devices, dated copies keep its history, the code goes to GitHub, and a set of contract cases keeps the coming phone app scoring exactly like the Mac. The full plan and the reasons are in **docs/DATA_AND_BACKUP.md**.

| Build | What | Status |
| :-- | :-- | :-- |
| D1 | Folder settings (`storage.json`), the safe move tool, a fixed test clock, the engine contract | Done |
| D2 | GitHub repo, code to `~/Developer/habit-arena`, data to `~/Library/Application Support/HabitArena` and iCloud Drive, Settings shows where data lives | Done |
| D3 | Daily history copy (`habit-arena-data` repo), weekly backups to iCloud, RECOVERY.md, a restore drill, the Time Machine reminder | Done |
| Then | Lite phone app (same rules.json, same contract cases) | Planned |

### R6.2 D2 and D3: what changed (November 21, 2026)

- **D2, the move (done by Will on his Mac):** code at `~/Developer/habit-arena`, pushed to the private `WillTran13/habit-arena`; events in `~/Library/Application Support/HabitArena/events`; weekly backups in `iCloud Drive/HabitArena/backups`. The totals matched before and after (174 Embers, level 2).
- **Settings → Data** (`static/js/views/settings.js`, `GET /api/storage`): where the event log, database and iCloud folder live (with Show in Finder), and four safety copies with their state: the daily history copy, weekly backups (with Restore), the restore drill, and Time Machine.
- **Daily history copy** (`core/history.py`, `tools/history.py`): copies the event files into a Git clone of the private `habit-arena-data` repo, commits only when something changed, and pushes. Runs from a launch agent at 03:30 (missed runs happen at wake), from the app every 20 hours (`backup.history_every_hours`), and by hand. Never asks for a password; a failed push keeps the local commit for the next run.
- **Weekly backups** now also run from an hourly check while the app is open (before: only at launch). Their numbers moved to `rules.json` (`backup.weekly_every_days`, `backup.weekly_keep`).
- **Restore drill** (`core/recovery.py`, `tools/storage.py drill`): restores the daily history and the newest weekly backup into throwaway folders and checks them against the live log. The result shows in Settings.
- **Time Machine reminder** (`core/timemachine.py`, Today card, SPEC 4t item 6): off until turned on; due after 90 days; Done, In 1 week, Turn off; +25 Embers at most every 90 days, computed from `backup_confirmed` events in `core/shop.py` (never LP). Done is refused when macOS still shows an old backup date. Undo works.
- **Schema 5:** a `backup_checks` table (the database rebuilds itself once).
- **Docs:** docs/RECOVERY.md (six cases and the drill), docs/DATA_AND_BACKUP.md updated, the Rewards chapter of the Codex.
- **Tests:** `tests/test_backups.py` (16) and `TestBackupsOverHttp`.

### R6.1 D1: what changed

- **Folders** (`core/paths.py`): each kind of file (`events`, `data`, `backups`, `cloud`) has its own location. Order: `HABIT_ARENA_HOME` (tests, demos), then `~/Library/Application Support/HabitArena/storage.json` (override with `HABIT_ARENA_STORAGE_FILE`), then the old place in the code folder. With no storage file, nothing changes. `core/sync.py` uses the `cloud` folder.
- **The move** (`tools/storage.py`): `status` shows every folder, its files, and the totals. `move --dry-run` shows the plan. `move` copies the event files and backups, checks each copy byte for byte, writes `storage.json`, rebuilds from the new copy, and compares the totals before and after; if they differ it removes `storage.json` again. It never deletes anything, and it stops if a different file already sits at the target.
- **Test clock** (`core/clock.py`, `tests/_sandbox.py`): `HABIT_ARENA_NOW` starts the clock at a fixed moment and lets it run forward. Tests start at 15:00 UTC today, so they no longer fail in the evening (the bedtime guard). Leftover direct calls to the system clock now go through `core/clock.py`. Two date-dependent tests were fixed (a busy-day test that crossed into next week on weekends, and a plural "match/matches" check). The suite passes on any day and at any hour.
- **Engine contract** (`contract/`, `core/contract.py`, `tools/contract.py`, `tests/test_contract.py`): six sample event logs with the numbers the Python engine gives. The phone app must give the same numbers. See contract/README.md.
- **Docs:** docs/DATA_AND_BACKUP.md (plan, reasons, sources, what to do when things go wrong), contract/README.md, SPEC.md section 4t.

## Revision 5: Rewards (Embers and the Wishlist)

**In one sentence:** every point you earn also gives Embers, and you spend Embers on real things you buy; LP and rank never go down (SPEC 4s).

| Chunk | What | Status |
| :-- | :-- | :-- |
| E1 | Embers, the Wishlist, Claim with a claim moment, Undo, Codex chapter | Done |
| E2 | World projects: spend Embers to build things in Vael's regions | Done |

### R5.1 How it works

- **Embers earned** = all `lp_ledger` points except `season_carry`, times `shop.embers_per_point` (1). **Spent** = the prices of claimed rewards. **Balance** = earned − spent. Past points count, so the first balance is the lifetime total.
- **Hours estimate:** lifetime Embers ÷ lifetime match hours gives Embers per hour; each reward shows its price in hours.
- **Events:** `wish_added`, `wish_updated`, `wish_removed`, `wish_claimed` (with the price at claim time). Table `wishes`. Undoable action kinds: `wish_added`, `wish_edited`, `wish_removed`, `wish_claimed`.
- **Claim rules:** only an open reward, only with enough Embers (`not_enough_embers`), only once (`wish_not_found` after). A claimed reward cannot be edited or removed; Undo opens it again and gives the Embers back.

### R5.2 Screens

- **Rewards page** (`#/rewards`, nav item with a flame icon): Ember balance with earned, spent, and Embers per hour; the list (cheapest first, progress bar, "Ready to claim" or "N more Embers", hours); the add form; the Claimed shelf (date and hours of work).
- **Claim:** a confirm card ("Did you buy it?"), then the claim moment: the seal stamps in, a "Claimed" stamp lands, sparks rise, the reward name, the price, "You earned this with about N hours of focused work," and the balance counts down. Undo button there too. Reduced motion shows the end state.
- **Rail:** Embers balance above Account level (links to Rewards). **Victory:** "+N Embers" under the LP.

### R5.3 Files and API

- `core/shop.py` (`embers`, `wishlist`, `clean_wish`), `core/events.py`, `core/database.py` (`wishes`), `core/queries.py` (`embers` in the state: balance and how many rewards you can claim), `core/codex.py` (values for the new chapter).
- `GET /api/shop`; `POST /api/shop/wish`, `/api/shop/wish/update`, `/api/shop/wish/remove`, `/api/shop/claim`.
- `config/rules.json` → `shop`; `locales/en.json` → `rewards`, `nav.rewards`, undo labels, Codex chapter "Rewards and Embers".
- `static/js/views/rewards.js`, `static/js/overlays.js` (`wish-form`, `claim`), `static/js/actions.js`, `static/js/main.js`, `static/js/icons.js` (`ember`), `static/app.css` section 20.
- Tests: `tests/test_shop.py`, `tests/test_api_flow.py` → `TestRewardsOverHttp`.

### R5.4 World projects (chunk E2)

- **What:** every region of the campaign has three projects: small, medium, and large. Prices come from `shop.project_costs` (300, 1,200, 4,000). The text lives in the sealed world file (`regions[].projects`: `id`, `size`, `name`, `about`, `built`), so a region's projects show only when the campaign has shown that region. Before January 1, 2027, the tab says when projects open.
- **Funding:** give Embers a little at a time (`shop.fund_steps`: 100 and 500), "Finish it" with the exact amount left, or "Give all" when you have less than that. Never more than is left, never more than your balance. Event `project_funded` (table `project_funds`); action kind `project_funded` (undoable). Funding counts as spent Embers.
- **Built:** when funds reach the cost, the project is built for good. A built moment plays (seal, "Built" stamp, sparks, "Built in {region}", and what changed there). Built projects show their "built" line on the Rewards page and under the region on the Season page's World tab ("You built here").
- **API:** `GET /api/shop` adds `projects` (`regions` with each project's cost, funded, left, pct, done, and `built`), `projects_open`, and `climb_starts`. `POST /api/shop/fund` (`id`, `amount`) returns the project, the region, the amount given, and `built_now`.
- **Content:** the project text source sits next to the other content sources; `content.py check` asks for one small, one medium, and one large project per region, with unique ids and all four texts.
- **Tests:** `tests/test_shop.py` → `TestWorldProjects`; `tests/test_api_flow.py` → `TestRewardsOverHttp.test_world_projects`.

### R5.5 The look: the Ember gem and the project drawings

- **Ember gem** (`static/js/gem.js`, `emberGem(size, options)`): a cut flame-crystal, drawn in code. Following common currency-icon practice: a strong silhouette that reads at 14 px, a dark rim in the gem's own color (not black), one highlight from the top left, and a simpler version under 28 px. The large version adds five facets, a bright core, facet lines, a gold claw setting, a glint that sweeps now and then, and two twinkling stars. Its colors are fixed (not themed), so the currency looks the same in every season. Shared gradients are added to the page once (`ensureGemDefs`). Class names start with `egem` (`.gem` is the Season page's milestone card).
- **Where it shows:** rail balance, prices, buttons, the Rewards hero (with slow light rays), the claim question, the claim moment (big gem, rays, a ring, gem shards that burst when the stamp lands, rising diamond sparks), and the victory screen ("+N Embers").
- **Project drawings** (`static/js/projectart.js`): 43 line drawings (lamp, forge, bell, bridge, lighthouse, and so on); each project names one (`art` in the world file; `content.py check` and a test keep the names in step). The frame shape tells the size: round (small), arched (medium), pointed arch (large). Not funded: a dashed plan on a faint grid. Funded part: warm light fills the drawing from the bottom, with a glowing edge line; after you give Embers, small gems fly from the button into the drawing and the light rises to the new level. Built: gold frame, gold drawing with a glow, the Ember at the frame's crown, and two twinkles. The built moment shows the drawing itself.
- **Region colors:** each region's banner and cards use the colors of the season that took you there (`colors` and `mode` on each region in `/api/shop`), so every place looks like its season. Light seasons get darker amber lines so the drawing stays readable.

### R5.6 Known test issue: fixed in Revision 6

Five older tests failed between 22:30 and 04:00 UTC because they finished a match "now" inside the bedtime window. Revision 6 (D1) gives tests a fixed clock; see R6.1.

## Revision 4: The campaign (season content for 2027 to 2036)

**In one sentence:** ten years of seasons (30 in all) are written, sealed, and stored as data in `content/`; the app reveals each one only when its time comes.

| Chunk | What | Status |
| :-- | :-- | :-- |
| C1 | World and 30 seasons as sealed content files, reveal rules, `/api/campaign`, checks | Done |
| Lore | Full writing for all 10 years: world myth and history, the ten tiers, regions, Legend bios, and every season's poems, chapters, and weekly whispers | Done |
| V1 | The game feel (presses, gold shimmer, page entrances, overlay open and close) and the season theme engine | Done |
| V2 | Season hub (story, whispers, Legends, world), teaser on Today, the season reveal | Done |
| C3 | Season mechanics and rules in the ledger, mid-season event, finale, rewards, Codex. **Must ship before January 1, 2027:** the Season page already describes each season's rules. | Next |
| Later | Sound (each season has a sound palette already) | Planned |

Also queued from the same discussion: a History page to edit any log (current season only), Apple Health sleep import (a Shortcut writes the last 48 hours to iCloud Drive), and a sleep streak (30-minute grace, no shields).

### R4.1 Design rules (agreed with Will, November 20, 2026)

- **Structure:** each year is one saga and one tier of a ten-tier tower. Each saga has three seasons: a **Rite** (the mood-board look: stone, iron, crimson, gold, slits of light), a **Voyage** (a related world), and a **Bloom** (a contrast, bright or eerie). The order changes from year to year, so it is not predictable.
- **Bloom seasons and the tower look:** some break out fully; some keep parts (stepped borders, light slits, reliefs, iron frames, gold rules). The mix is fixed in the files and checked.
- **World:** like League, each season brings one new Legend from one region, and Legends are connected (family, rivals, teachers) and appear in each other's seasons.
- **Culture:** places are inspired by real cultures, but no real name is used, like Vice City for Miami. A check fails if a real name appears.
- **Tone:** discipline is chosen, never forced. A missed day is weather, not sin.
- **Spoilers:** future seasons stay sealed. The app shows a locked card, then a teaser 14 days before (name, tagline, colors, one line), then the full season. Chapters unlock on weeks 1, 3, 6, 9, 12, and 15; one whisper per week. The epilogue and the tier gift open when the season ends. A Legend shows one bio paragraph when you meet them and the rest after their season (or later, for two Legends with secrets). History entries and factions can be marked to open with a later season.
- **All ten years are written in full** (chapter text, poems, whispers), so nothing depends on a later writing step. The text can still be edited with `tools/content.py`.
- **Visuals first, sound later.**

### R4.2 The game feel and season themes (chunk V1)

**The feel** (`static/js/feel.js`, `app.css` section 17). Inspired by game clients: quick, physical answers to every press, never in the way.

| Where | What happens |
| :-- | :-- |
| Every button, nav item, choice, check | Presses in by 1 px; a soft ring of light spreads from the point you pressed |
| Gold buttons | A band of light crosses on hover and the face lifts; pressing pushes it in |
| Outline buttons | A gold glow on hover |
| Navigation | The current page wears a small glowing gold diamond; hover warms the row from the left |
| A finished task, a picked option | Blooms once |
| Changing page | The page rises a few pixels and a hairline of light crosses under the title |
| Overlays | The scrim fades; the panel arrives with a little weight and its border flares; a gold diamond sits at the top. On close, it fades out while the app is already usable. The entrance plays once, not on every update |
| Toasts | Slide up with a gold edge and fade out |
| Close buttons | Turn a quarter on hover |

Reduced motion (the Settings switch or the system setting) turns all of it off.

**Season themes** (`static/js/theme.js`, `app.css` section 18). When a campaign season is current, its `theme` becomes the app's colors: page, surfaces, text, gold, accents, lines, and inputs. Light seasons switch the whole app to a light look. Derived colors are checked for contrast (`tests/test_theme.py`, runs where Node.js is installed). Each theme also sets:

| Theme field | Effect |
| :-- | :-- |
| `type.display` | The title face: classical serif (Cinzel), wide sans (Syncopate), brush serif (Cormorant Garamond), rounded serif (Fraunces), rounded sans (Nunito). Numbers and ranks keep Cinzel |
| `border` | The shape of every frame: stepped corners, inlay, rounded, neon glow, and others |
| `texture` | A faint pattern behind everything: stone, marble, weave, metal, water |
| `light` | Where the glow comes from: slits, low sun, lanterns, forge, neon, aurora, moon, storm flashes |
| `tower_elements` | Pieces of the tower look kept: stepped double line, light slits, carved relief band, iron frame, gold rule under titles |

Before 2027 no campaign season is current, so the app keeps its own look. Chart colors now follow the theme too.

**Checking a theme:** open the app with `?preview=2027-S1`. A season that is still sealed shows only when the server runs with `HABIT_ARENA_DEV=1`, so the real app cannot spoil a future look.

### R4.3 What each season holds (no spoilers)

| Part | Shown |
| :-- | :-- |
| Invocation (a short poem) | When the season opens |
| Premise, region lore and saying, the new Legend, acts and twist | When the season opens |
| Mechanic, season rule, event, finale, rewards (each with in-world lore) | When the season opens |
| 6 story chapters (about 120 words each) | Weeks 1, 3, 6, 9, 12, 15 |
| 17 whispers (one line a week: sayings, quotes, small news) | One per week |
| Epilogue (a short poem) and the tier gift | When the season ends |

The world file holds the creation verse, the history of Vael, the ten tiers with their inscriptions, the Bell, the Undertow, six factions, sayings, 18 regions (lore and a saying each), and 30 Legends (bio, five quotes, and a verse each). Legends are tied to each other and appear in each other's seasons.

### R4.4 Files and API

- `content/manifest.json`, `content/sealed/*.seal`, `content/README.md` (how to edit without spoilers).
- `core/content.py`: unseal, reveal stage per date (`sealed`, `teaser`, `current`, `past`), `campaign(today)` (only what may show), and `check_all()`.
- `tools/content.py`: `check`, `list`, `open KEY`, `seal KEY`. Opened files go to `content/_open/` (ignored by git).
- `config/rules.json` → `campaign`: `teaser_days` 14, `chapter_weeks`, `max_rule_pct` 25.
- `GET /api/campaign`; `GET /api/campaign/preview?key=` (a season's theme; sealed seasons only with `HABIT_ARENA_DEV=1`); the app state has `campaign` (current season name and theme, teaser, saga).
- Tests: `tests/test_content.py` (every file valid, nothing shows early, chapters by week, no leaks, past seasons open fully).

### R4.5 The Season hub and the season opening (chunk V2)

**Season page** (`#/season`, tabs as routes `#/season/story`, `/legends`, `/world`):

| Tab | Before January 1, 2027 | During a season |
| :-- | :-- | :-- |
| Season | Prologue card (first teaser date), or the teaser card from December 18; then the ranked season, unlocks, milestones, history | The season's mark and tier, region, first lines of the invocation, week and act, buttons (read the story, replay the opening, recap); whisper of the week; four cards (mechanic, season rule, mid-season event, finale) with lore; rewards; then the ranked parts |
| Story | Locked note | Invocation, premise, acts (later acts show only their name and start week), chapters (locked ones show the week they open), whispers so far, past seasons (ending, gift, all chapters) |
| Legends | Locked note | Everyone met so far; the new Legend first. A Legend opens a page: about, bio (more after their season), quotes, verse and ties when open. A tie to someone not met yet stays unnamed |
| World | Locked note | Premise, the rule of the climb, creation verse, the tower (ten tiers; reached ones show name and inscription), history, regions visited, factions, sayings, words |

**Today:** a teaser card in the coming season's colors (December 18 to 31, and two weeks before every later season); a whisper line under the day line; a notice for the newest chapter not read yet. The rail chip shows the campaign season's mark, name, week, and a small diamond while a chapter is unread.

**The season opening** (`reveal` overlay) plays once per season, on its own, the first time the app opens in a new season (not during a match or another overlay). It shows the last season's ending and gift in the old season's colors, then the new season: the mark draws itself, the tier and kind, the name, the tagline, and the invocation line by line. Skip and Escape close it; "Replay the opening" on the Season page plays it again. Reduced motion shows everything at once.

**Seen marks** (chapters read, opening played, ending shown) are per browser, in `localStorage` (`ha.chapters`, `ha.reveal`, `ha.epilogue`). They are conveniences only: nothing is scored from them, and a new browser simply shows the opening once more.

**Season marks** are drawn in code (`static/js/campaign.js`, `emblem()`): a stepped tower for a Rite, a horizon for a Voyage, five petals for a Bloom, with the tier in Roman numerals. Legends get a lettered diamond (`monogram()`).

**Dev date:** with `HABIT_ARENA_DEV=1`, `HABIT_ARENA_CAMPAIGN_DATE=YYYY-MM-DD` makes `/api/campaign` and the app state act as if it were that day (to test the teaser, a season, or an ending). Without dev mode the variable is ignored.

**Files:** `static/js/campaign.js` (new: marks, numerals, seen marks, `revealPages`, `revealDue`), `static/js/views/season.js` (rewritten as the hub), `static/js/overlays.js` (`chapter`, `legend`, `reveal`), `static/js/views/today.js`, `static/js/main.js` (rail chip, opening on its own), `static/js/actions.js` (`open-chapter`, `open-legend`, `campaign-reveal`, `reveal-next`), `static/app.css` section 19, `locales/en.json` → `campaign`, `core/content.py` (`campaign_today`, `today` in `/api/campaign`), `core/queries.py` (`campaign` in the state: current week, whisper, chapter list without text, ended season, teaser with colors and hook).

**Tests:** `tests/test_content.py` → `TestCampaignHub` (dev date only in dev mode, state brief at week 7, after a season ends, during the teaser, before the teaser); `tests/test_theme.py` → `TestCampaignScreens` runs `tests/campaign_check.mjs` (opening once per season, ending then opening, replay, chapter read marks, marks for all three kinds).

## Revision 3: Undo and the Day-by-Day Schedule

*Built in chunks, November 20, 2026. Each chunk is one commit on the `revision-2` branch.*

| Chunk | What | Status |
| :-- | :-- | :-- |
| U1 | Undo engine: actions, undo and redo events, replay | Done |
| U2 | Undo button on messages, ⌘Z and ⇧⌘Z, "Undo this match" | Done |
| U3 | Today's log, Codex (Quick Start), docs, tests | Done |
| S1 | Work schedule per day (AM, PM, Full day, Off) | Done |
| S2 | Healthy-week check and suggested plan | Done |
| S3 | Today, Weekly Checkup, Schedule badge, Codex, docs | Done |

### R3.1 Undo: how it works

**In one sentence:** every logging click is one *action*; Undo adds an "undone" line to the event log, and the app rebuilds everything as if that action never happened.

- **Actions.** A click can write several events. The Weekly Checkup, for example, writes CP, goal changes, the plan, and settings. All events from one click share an `action_id`. One more event, `action_logged`, names the action (kind and details such as the quest title), so today's log can show it.
- **Undo and redo.** Undo appends `action_undone`; Redo appends `action_restored`. The log is append-only, so nothing is ever deleted.
- **Replay.** On each rebuild, the app reads the undo and redo lines and finds the events to skip. When that set changes, it empties the tables the log fills and replays the whole log without the skipped events. Points, streaks, ranks, and stats then recompute. On 11 weeks of demo data (285 events) this takes about 0.07 seconds. Season snapshots and the last sync time are kept, because they are not built from the log.
- **Matches.** Undoing a finished match also skips its start, so the whole match disappears and no timer comes back.
- **iPhone.** A phone event has no `action_id`; it is its own action. It shows in today's log with an "iPhone" tag and can be undone from the Mac.
- **Limits.** Only actions from today's logical day (since 04:00) can be undone. Settings, starting a match, and creating a Champion are not actions: change them directly, use End match, or retire the Champion.

### R3.2 Undo: where you use it

| Place | What it does |
| :-- | :-- |
| Message after a click | An **Undo** button for 7 seconds. After Undo, the message says "Undone: …" with **Redo**. |
| ⌘Z / ⇧⌘Z | Undo your newest action today / bring back the last one you undid. Inside a text field, ⌘Z stays the normal text undo. |
| Victory screen | **Undo this match**, for a wrong outcome or a match logged by mistake. |
| Today → Today's log | The 5 newest actions with Undo or Redo; **All N** opens the full list for today. |

### R3.3 Undo: files and API

- `core/events.py`: `user_action()` groups events; `compute_voided()` finds what to skip; the replay in `rebuild_database()`.
- `core/undo.py`: `today_actions()`, `undo_action()`, `redo_action()`.
- `core/database.py`: the `actions` table (schema version 3; version 4 adds the schedule tables). A new schema version rebuilds from the log once on first start.
- `server.py`: `ACTION_KINDS` says which requests are actions; `POST /api/actions/undo` and `POST /api/actions/redo` (no `action_id` means the newest, like ⌘Z); the app state has `today_actions`.
- `static/js`: Undo on messages (`core.js`), labels (`components.js`, `undo.labels` in `en.json`), ⌘Z (`main.js`), today's log (`views/today.js`, `overlays.js`).
- Tests: `tests/test_undo.py` (engine, phone events, today only, redo order, append-only log) and `TestUndoOverHttp` in `tests/test_api_flow.py`.

### R3.4 Work schedule: the rules

Agreed with Will on November 20, 2026:
- Each day is **AM** (07:30–16:00), **PM** (15:00–23:30), **Full day** (07:30–23:30), or **Off**. Times can be edited for any single day. A day with nothing set counts as Off.
- You enter a week at a time and can edit it later.
- A healthy week means: **enough sleep** (7.5 hours between bedtime and waking), **no short nights** (a late shift followed by an early one), and **one rest day** with no matches. See R3.7.
- When a week looks unhealthy, the app **suggests** changes; nothing changes until you tap Apply.
- **Work sets the shifts** (5 of 7 days, new each week), so a suggestion never changes a shift.
- **Get-ready time:** 60 minutes from waking up to leaving home. **Travel:** 10 minutes each way. **Wind-down time:** 60 minutes from getting home to sleep. All three are in Settings → Work and sleep.
- **Regular bedtime:** 23:30. It is the bedtime before a day off and the latest bedtime on other nights.
- "Slept in my window" (+15 CP) and the sleep-window guard use the bedtime from your schedule, so going to sleep on time after a PM shift is what earns the CP.

**Bedtime for the night after day D:**

```text
earliest = end of D's shift + travel + wind-down          (no shift on D: no earliest)
latest   = start of D+1's shift − travel − get-ready − 7.5 h   (D+1 off: no latest)
bedtime  = the later of earliest and (the earlier of regular bedtime and latest)
wake     = the earlier of (bedtime + 7.5 h) and (start of D+1's shift − travel − get-ready)
```

Examples with the defaults: AM before AM → bed 22:50. PM before PM → bed 00:40, 7.5 h. PM before AM → bed 00:40, wake 06:20, **5.7 h: a short night**. Full day before Off → bed 00:40.

**What follows the day's shift (not a weekly setting any more):**

| Thing | Before (Revision 2) | Now |
| :-- | :-- | :-- |
| Prime hours | One window for the week's shift (morning or evening) | A window per day type: AM days 17:30–20:00, PM days and days off 09:00–12:00, Full days none. Editable in Settings. |
| Bedtime | Two fixed times (morning shift, evening shift) | Computed each night from the schedule (formula above) |
| Sleep-window guard (0 LP for a match that starts less than 1 h before bedtime) | Fixed bedtime | That night's bedtime, as the schedule was when the match started |
| Shutdown note CP | Before the fixed bedtime | Before that night's bedtime |
| Weekly Checkup | Asked for next week's shift | The Plan step has the week's shifts and the healthy-week check (R3.8) |

Old matches keep their LP: the ledger uses the schedule and settings **as they were** when each match started (`schedule_history`, `settings_history`), so a later edit never rewrites the past.

### R3.5 Work schedule: where you use it

| Place | What it does |
| :-- | :-- |
| **Schedule** page (sidebar; on iPhone size under More) | Two weeks side by side. Tap AM, PM, Full day, or Off for each day; tap the times to give one day its own times. Each day shows that night's bedtime, hours of sleep (amber when short), and prime hours. Changes are a draft until **Save week**; one save is one action, so Undo and ⌘Z take it back. **Copy last week** copies the first week into the second. Arrows move by a week. |
| Today | Under the date: today's shift, tonight's bedtime, and tomorrow's wake-up, with a link to the Schedule. More in R3.8. |
| Settings → Work and sleep | Default shift times, regular bedtime, get-ready, wind-down, and travel minutes, prime hours per day type, weekly capacity. |

### R3.6 Work schedule: files and API

- `config/rules.json`: `schedule` (day types and default times, sleep target 7.5 h, get-ready 60, wind-down 60, travel 10, regular bedtime 23:30, late-shift hour 20) and `prime_hours` per day type. The old `shifts` block is gone.
- `core/schedule.py` (new): `prefs_from()` merges Settings over the rules; `plan_day()` gives one day's shift, prime hours, bedtime, wake, sleep hours, short night and turnaround flags; `ScheduleHistory` gives the schedule as it was at a time.
- Events: `schedule_week_set` (many days) and `schedule_day_set` (one day). Each day: `date`, `type` (`am`, `pm`, `full`, `off`, or `unset` to clear), optional `start` and `end`. Tables `schedule_days` and `schedule_history`.
- `server.py`: `GET /api/schedule?week=YYYY-MM-DD` (two weeks of day plans from that Monday, plus default times); `POST /api/schedule/week` and `POST /api/schedule/day` (both undoable actions); `POST /api/schedule/preview` (the same two weeks with unsaved changes on top; saves nothing). The app state has `schedule` (today, tomorrow, this week, days set), `shift` (today's type), `bedtime`, and `prime`.
- `core/ledger.py`, `core/stats.py`, `core/queries.py`: use the day's plan instead of a weekly shift.
- `static/js/views/schedule.js` (new), `views/settings.js`, `views/today.js`; text under `schedule` and `settings` in `locales/en.json`.
- Tests: `tests/test_schedule.py` (bedtime and sleep, prime hours by day, input checks, ledger uses the schedule as it was, shutdown CP) and `TestScheduleOverHttp` in `tests/test_api_flow.py`.

### R3.7 Healthy-week check (chunk S2)

**In one sentence:** for each week, the app checks sleep and the rest day, and suggests lighter days around the shifts work gives you.

| Check | Passes when | Notes |
| :-- | :-- | :-- |
| Sleep | Every night gives 7.5 h or more | A night is short only when a late shift is followed by an early one, so "enough sleep" and "no short nights" find the same nights. The night into Monday (from the Sunday before) counts. |
| Rest day | At least one day with no matches | A planned rest day is a Busy day with the reason `rest`. A day of the week that already passed with no matches also counts. A Busy day for another reason (Exam, Long shift) does not. |

**Status:** `healthy` (nothing to fix), `planned` (the rest day is set, and every short night is followed by a Busy day or the rest day), or `fix`. A week with a turnaround can never be `healthy`, because work sets the shift; `planned` is the best it can be.

**Suggestions** (only for days still ahead; today counts while it has no match):
1. **Rest day.** When no rest day is set, pick the hardest day ahead. Score (`schedule.health.rest_score` in `rules.json`): +3 after a short night, +2 for a Full day, +1 for an AM or PM day, 0 for a day off. Ties go to the later day.
2. **Busy day after a short night.** For each short night into a day that is not already a Busy day or the rest day. A Busy day keeps the streak safe and shrinks weekly goals (goal × free days ÷ 7).

**Apply:** you approve each suggestion (Apply) or all of them (Apply all). Applying writes `busy_day_marked` events with the reason `rest` or `short_night`. One Apply is one action, so Undo and ⌘Z take it back. Apply is off while the week has unsaved changes.

**Where:** under each week on the Schedule page, and in the Weekly Checkup (R3.8). Days show a "Rest day" or "Busy: …" chip. The app state has `schedule.health.this_week` and `schedule.health.next_week`.

**What counts as "to fix":** only what can still change: a missing rest day while days are left in the week, and short nights still ahead with no lighter day after them. A short night that already happened is shown as "Already past" and does not count.

**Files and API:**
- `core/health.py` (new): `check_week()` (pure: plans, Busy days, match days, today) and `check_weeks()` (reads the database).
- `server.py`: `GET /api/schedule` and `POST /api/schedule/preview` return `health` (two weeks) and `busy`; `POST /api/schedule/apply` with `items: [{kind: "rest" | "busy", date}]`.
- Busy-day reasons are now stored as keys (`rest`, `short_night`, `shift`, `travel`, …) and shown with `deadlines.busy_reasons` in `en.json`. Older Busy days stored the label text; the app still shows those as they are.
- Tests: `tests/test_health.py` (sleep, the night into Monday, past days, travel, rest-day choice, status) and `TestHealthyWeekOverHttp` in `tests/test_api_flow.py`.

### R3.8 Schedule on Today, in the Checkup, and in the Codex (chunk S3)

| Place | What you see |
| :-- | :-- |
| Today, under the date | "PM shift 15:00–23:30. Bedtime 00:40, up 06:20." and an Edit link. No shift set: "No shift set for today" and a Set schedule link. |
| Today, notice: rest day | On a planned rest day: "Rest day. No matches needed today." with **Log planned rest day · +10 CP** (the button hides once logged). The hero says the same. |
| Today, notice: short night tonight | When tonight is short: bedtime, wake-up, hours of sleep, and the 0 LP rule for late matches. |
| Today, notice: next week | When next week has days set and something to fix (and the Checkup card is not showing): a link to the Schedule. |
| Sidebar badge on Schedule | How many things you can still fix this week and next week (weeks with no days set are not counted). |
| Weekly Checkup → Plan | The shifts for the planned week (7 days, AM / PM / Full / Off), with bedtime and sleep per night, then the healthy-week check with Apply. Changes are a draft until **Save shifts**; Next, a step tab, or Commit saves the draft first; Skip drops it. Commit shows "N of 7 days set" and the week's status. |
| Leaving the Schedule page with unsaved changes | A message says the draft stays, with **Back to Schedule**. |
| Codex | Quick Start (enter your shifts), Matches (prime hours by day type), LP (the sleep window uses that night's bedtime), Vitality and Balance (bedtime rules, healthy week, suggestions), Busy days (rest day, short night), Weekly Checkup (shifts in Plan). Still 11 chapters; numbers come from `rules.json`. |

The planned week in the Checkup is the week after the week it reviews: on Sunday, next week; on Monday, the week that just started.

---

## 0. Revision 2: What Changed and Why

*Revision by Claude, November 19, 2026. Sections 1 to 8 below are the original build notes, corrected where Revision 2 changed a fact.*

### 0.1 In one minute

- **The interface was broken.** `static/index.html` used Tailwind CSS class names (`flex`, `bg-black/60`, `max-w-7xl` and so on), but Tailwind was never loaded. Most layout and color rules did nothing. Revision 2 replaces the whole interface.
- **The engine design was good; some rules were wrong.** The event log, the SQLite rebuild, and the rules in `config/rules.json` stay. Revision 2 fixes the time, scoring, and streak bugs listed in 0.3.
- **Your data is safe.** The event log format did not change. On the first start, the app sees the old database version (`schema_version` in the `meta` table) and rebuilds SQLite from `events/*.jsonl`. Nothing is deleted.

### 0.2 What stayed the same

- Python 3 standard library server + SQLite + plain browser code. No install, no build step, no accounts.
- `events/<device>.jsonl` is the source of truth; SQLite is rebuilt from it.
- Every number lives in `config/rules.json`; every user-facing word lives in `locales/en.json`.
- Day boundary 04:00 local time, week boundary Monday 04:00, timestamps stored in UTC.
- Obsidian `Banked.md` export, weekly backups, iCloud sync, the 4 Apple Shortcuts, Trello import, Codex, seasons, the menu bar launcher.

### 0.3 Engine fixes

| # | Problem in the first build | What you would see | Fix in Revision 2 |
| :-- | :-- | :-- | :-- |
| 1 | The 04:00 day boundary ran on UTC time, not local time. | A match at 9 PM Pacific time (05:00 UTC) counted for the next day. Daily streaks and caps split days in the wrong place. | `core/clock.py` turns every stored UTC time into local time first. `HABIT_ARENA_TZ` can force a time zone. |
| 2 | LP was saved once, when an event was written. Bonuses were saved as fake matches (`node_bonus_…`, `balanced_bonus_…`, `clash_bonus_…`). | Extra "wins" from skill nodes and bonuses. Streaks, stats, and the first-win bonus counted things that were not matches. iPhone events could score differently from Mac events. | One **LP ledger** (`core/ledger.py`) computes every LP and CP point from the facts during each rebuild. Bonuses are ledger rows with a source (`match`, `weekly_goal`, `balanced_week`, `node`, `clash_victory`, `season_carry`, `care`). The same rules run for every device. |
| 3 | The current week counted as a missed week. | The weekly streak showed 0 every Monday. | The open week can extend a streak, never break it. |
| 4 | A match had no clear life cycle. | Ending early, closing the window, or a phone start could leave a match half-counted. | Events `match_started`, `match_canceled`, `match_finished`. Under 10 minutes: "End match" removes it, no penalty. Counted length = the shorter of planned time and real time. The timer uses the clock, so Mac sleep does not break it. |
| 5 | Caps and limits were hard to see. | 0 LP with no reason. | The ledger stores a reason ("guard"): daily LP cap, 4-hour focus limit, sleep window. The Victory screen and match history show it. The match still counts as a win for streaks. |
| 6 | A settings change rewrote the past. *(Found and fixed during this revision.)* | Changing bedtime today gave LP to an old sleep-window match. | Settings and Champion goals are applied "as they were" at the time of each match (`settings_history`, `champion_history`). |
| 7 | Deadline pace counted one free win for every deadline of that Champion, and counted earlier matches from the same day. | Pace looked better than it was; a new deadline started at "1 of 5". | A win linked to a deadline counts for it. A free win counts once, for the Champion's most urgent open deadline that existed when the match started. |
| 8 | Season reset, placements, and carry-over ran outside the scoring path. | Recaps and ranks could disagree. | The ledger applies season carry-over (by activity in the last 8 weeks), the yearly reset, and placements (2x LP for the first 5 wins). |
| 9 | Ranks did not match the spec's curve (section 4m). | Too fast or too slow climbs. | `core/curve_check.py` simulates a season with the real ledger. Tier thresholds are scaled ×1.32, the closest fit possible (see 0.5). |
| 10 | The server listened on every network. | Anyone on the same Wi-Fi could open the app. | It listens only on this Mac (127.0.0.1). Use `./run.sh --lan` when the iPhone needs to reach it. |
| 11 | Tests could write into the real `events/` and `data/` folders. | Test data mixed with real data. | `tests/_sandbox.py` gives every test run a temporary folder and a fixed time zone. |
| 12 | iPhone events were read only when you pressed Sync. | A run logged on the phone did not show up on the Mac. | Spec 4n.3: the Mac reads the iPhone file on launch and whenever it changes (checked on each refresh, about every 20 seconds). |

Smaller fixes: prime hours are your own window per shift (spec 4e.6 and 4e "Prime hours follow the shift"); bedtime is per shift; the Weekly Checkup pins your plan on Today; Vitality's weekly goal is a Balanced Week; Recovery week (after a Clash) halves goals in any week it touches; quick capture parses `#tag`, dates, `~s ~m ~l`, and `!main`; streak messages use correct singular and plural.

### 0.4 The new interface

**Design.** Dark art deco. Navy surfaces with stepped "deco" corners, gold for actions and ranks, teal only for live things (a running match, shields). Amber means "look at this"; the app never uses red, so nothing reads as failure. Titles and ranks use Cinzel; everything else uses Inter. Both fonts are bundled in `static/fonts` (OFL license), so the app works offline. The first build loaded fonts from Google on every start.

**Screens.**

| Screen | What it is for |
| :-- | :-- |
| Today | The Main Quest with its first physical step and one Start button (glows in prime hours). Up next (or one quest only on hard days). Shutdown note in the evening. Your Champions as compact rows. A side board: weekly streak, daily streak, shields, Balance (LP vs CP), Vitality care buttons, focus today, deadlines. Notices for Checkup, Clash, Recovery, overload, Finals. |
| Champions | Active Champions as medallions (crest, rank, marks, weekly goal, streak, mastery), Vitality, the Bench. |
| Champion profile | Rank crest and LP, weekly goal, streak, mastery, where the LP came from, the skill tree (start, finish, reopen nodes; add branches), quests, deadlines, weekly hours, a 26-week heatmap, match history with reasons, blocker log, seasons, mastery path. Vitality has its own profile with weekly CP and a care log. |
| Deadlines | Each deadline against its plan line (ahead, on pace, behind), "N matches this week keep you on pace", capacity check, Clash start and finish, a 14-day busy-day strip with reasons. |
| Stats | Week, month, season, year, all time, for all or one Champion: focus hours, ship rate, prime-time hit rate, balance; weekly bars, heatmap, LP per Champion, time of day, weekday, outcomes, care share with the Balanced Week line, top blockers, play style. Every chart has a table view. |
| Season | Season progress, the unlock calendar, lifetime milestones, past seasons, Season Recap and Year Wrapped stories. |
| Codex | Every rule with live numbers from `rules.json`, search, related rules, "Propose change" into the Changelog. |
| Settings | Shift, prime hours, bedtime, capacity, one-quest mode, sound, reduce motion, macOS Focus, Obsidian and iCloud folders, Trello, iPhone (sync, Shortcut recipes with the exact event line, NFC links), backups and restore, keyboard map. |

**The match loop.** Start (energy check; low energy offers a 10-minute warm-up) → Arena (a dial timer; Hide keeps it running in the sidebar) → Outcome (Shipped, Progress, Stuck; "Quest is done" counts as Shipped) → Victory (LP count-up, marks, promotion; under 3 seconds; click or Enter skips) → Recall break (+2 CP when finished; a long break after 3 matches in a row).

**Other overlays.** Capture (⌘K) shows where the quest will go before you press Enter. Forms for quests, Champions, deadlines, skill nodes, busy days. The 4-step Weekly Checkup (Look, Reflect, Plan, Commit) with a live capacity check and suggestions you can apply. Season Recap (8 cards) and Year Wrapped (12 cards) with the roster plan and next year's goal.

**Keyboard.** Space start match · N add quest · ⌘K capture · ⌘Z undo · ⇧⌘Z redo · ? Codex · 1–5 start a match on that Champion · Esc close · ← → recap cards · G then T, C, D, or S to jump to Today, Champions, Deadlines, Stats.

**Quality.** Visible keyboard focus. Reduce motion (a setting, and it also follows the Mac setting). Chart colors checked for color-blind readers; numbers never rely on color alone. Typed text survives the 20-second auto-refresh (the refresh picks up iPhone events and day changes). Works from a wide Mac window down to phone width (a bottom tab bar with a More sheet). Server errors arrive with a code, and the wording comes from `en.json`.

**Removed.** The first build had an in-browser imitation of iPhone widgets. It did not connect to anything, so it is gone. The real iPhone path is Apple Shortcuts + `summary.json` (section 6); Settings → iPhone lists each Shortcut's steps, the exact line it writes, and the NFC links.

### 0.5 Decisions to confirm

1. **Prime hours defaults.** Morning shift 07:00–09:30, evening shift 09:30–13:00. Change them in Settings.
2. **Rank curve.** No single scale hits every target in spec 4m.7, so the tiers use the closest fit (×1.32): 7 wins a week lands exactly on Diamond II; 4 a week is 1 division above Emerald IV; 2 a week is 2 divisions above Gold II; 10 and 14 a week are 1 division under Grandmaster and Challenger. New thresholds: Iron 0, Bronze 265, Silver 660, Gold 1320, Platinum 1980, Emerald 2840, Diamond 3895, Master 5080, Grandmaster 5940, Challenger 7390 LP. Run `python3 -m core.curve_check` to see the table.
3. **Account weekly streak.** A week counts when at least one non-Vitality Champion meets its goal.
4. **Recovery week.** Any calendar week that touches a recovery day gets 50% goals.
5. **Free wins and deadlines.** A free win counts for the most urgent open deadline only (fix 7).
6. **Tech stack.** Spec section 8 names Tauri + React. Revision 2 keeps Python + the browser: nothing to install, and the same server can sit behind a Tauri window later.
7. **Network.** This Mac only by default; `--lan` opens it to your Wi-Fi.

### 0.6 How it was checked

- 80 automated tests passed at the end of Revision 2 (135 after Revision 4 V1; `./run.sh test`), with new tests for local time, the open week, the ledger, settings history, deadline counting, and a full HTTP flow.
- A headless browser ran every screen and overlay at 1440×900 and 390×844 (phone size) on 11 weeks of demo data: start → arena → outcome → victory with a promotion → recall; capture; every form; Weekly Checkup; Clash start and finish; recap stories; keyboard shortcuts; auto-refresh while typing. No console errors.

### 0.7 Front-end files (new)

```text
static/
├── index.html          # Shell: loads app.css and js/main.js
├── app.css             # Design system: tokens, components, screens, motion, responsive
├── fonts/              # Cinzel + Inter (woff2) with OFL licenses
├── icon.svg            # App icon (shield + gold gem)
├── manifest.json       # Add to Home Screen
└── js/
    ├── main.js         # Shell, router (#/today …), keyboard, auto-refresh, timers
    ├── core.js         # Escaped HTML templates, API calls, store, wording, toasts, sound
    ├── actions.js      # Every button (data-action), form (data-submit), control change
    ├── overlays.js     # Start, Arena, Outcome, Victory, Recall, Capture, forms, Checkup, stories
    ├── components.js   # Shared pieces: roster rows, medallions, quest rows, pace bars
    ├── charts.js       # Bars, lines, heatmap, split bar, table views
    ├── art.js          # Rank crests, marks, flame, shields, the match dial
    ├── icons.js        # Line icons
    └── views/          # today, champions (and profile), deadlines, stats, season, codex, settings
```

---

## 1. Project Overview & Philosophy

**Habit Arena** turns skills, habits, and coursework into an engaging game inspired by Strava's weekly streak primacy and League of Legends' competitive rank climb, while strictly upholding **anti-discouragement principles**:
- **No LP Loss:** Points never go down. Being honest about getting stuck never breaks your streak.
- **Weekly Streak Primacy:** Missing one busy day does not break your climb; meeting your weekly target keeps your streak intact. The current week never breaks a streak.
- **Shields System:** Earn 1 shield for every 7th day with a win (up to 3) to automatically cover missed days.
- **70/30 Vitality Rule:** Progress requires sustainability. Self-care actions (breaks, sleep, workouts, meals outside, rest days) earn Care Points (CP) to balance focus work.
- **Zero External Dependencies:** Python 3 standard library (`http.server`, `sqlite3`, `json`, `datetime`, `urllib`) on the backend; plain HTML, JavaScript modules, and CSS with inline SVG on the frontend; fonts bundled.
- **Local-First & Private:** Source of truth is an append-only JSONL event log (`events/<device>.jsonl`). SQLite is rebuilt from these logs. No accounts, no cloud database, no tracking. The server only listens on this Mac unless you start it with `--lan`.

---

## 2. Key File Paths

- **Project Root:**
  ```text
  habit-arena/   (wherever you cloned it)
  ```
- **Quick Launch Script:**
  ```text
  run.sh
  ```
- **Web Server:**
  ```text
  server.py
  ```
- **Menu Bar / Terminal Companion:**
  ```text
  menubar.py
  ```
- **Rule Configurations & Numbers:**
  ```text
  config/rules.json
  ```
- **UI Copy & Glossaries (No Guilt Words):**
  ```text
  locales/en.json
  ```
- **Interface (Revision 2):**
  ```text
  static/
  ```
- **Apple Shortcuts Guides & Definitions:**
  ```text
  shortcuts/README.md
  ```

---

## 3. Full Summary of What Was Built (Stages 1 – 10)

*Items marked **(R2)** changed in Revision 2.*

### Stage 1: Core Loop (Events & Database Rebuilder)
- Append-only event sourcing (`core/events.py`). Every action (match started, match finished, quest created, care action logged) is stored as a JSON event in `events/<device>.jsonl`.
- SQLite database schema (`core/database.py`) rebuilt idempotently by reading all event files. **(R2)** A schema version in the `meta` table; an old database is rebuilt from events automatically.
- Laptop sleep-resilient match timer calculating elapsed duration from start and end clock times. **(R2)** Start, cancel (under 10 minutes), and finish events.
- Outcome selection screen: **Shipped** (win + bonus), **Progress** (win), **Stuck** (win + blocker log).
- Permanent Vitality champion auto-seeded into SQLite.

### Stage 2: Scoring, Ranks, Marks & Streaks
- LP calculation: Iron (0 LP) to Challenger. **(R2)** All LP and CP now come from one ledger (`core/ledger.py`); thresholds scaled ×1.32 (Challenger at 7390 LP).
- 4 diamond marks per division (Wild Rift style).
- Apex tier gate: Master, Grandmaster, and Challenger require a weekly streak of 6 or more.
- Lifetime Champion Mastery levels M1 to M7 based on total focus hours.
- Daily LP cap: max 3 wins per champion per day earn LP (stops grinding).
- Daily 4-hour focus limit guard.
- 04:00 local day boundary and Monday 04:00 week boundary (`core/streaks.py`). **(R2)** Computed in local time (`core/clock.py`).
- Automatic shield replenishment (1 shield per 7th win day, max 3) and auto-consumption on missed days.

### Stage 3: Home & Style — dark art deco
- **(R2)** Rebuilt: `static/app.css` + `static/js/` (section 0.4). The first build's `style.css` relied on Tailwind classes that never loaded.
- Skill tree hierarchy (`core/tree.py`): branches and nodes with unlock dependencies.
- WIP limit of 1: only 1 skill-tree node can be In Progress at a time.
- Quick capture bar (<kbd>⌘K</kbd>). **(R2)** Parses `#tag` (Champion by id, name, a word, or initials), dates (`today`, `tomorrow`, `friday`, `dec 5`, `in 3 days`, ISO), sizes `~s ~m ~l`, and `!main`. A live preview shows the result before saving.
- Energy check: High, Medium, or Low (suggests 10-minute warm-up matches).
- Daily shutdown note (+5 CP before bedtime) and the next morning's first step.
- 10-day inactivity soft dimming on Champion cards.

### Stage 4: Victory Screen & Animations
- LP count-up animation.
- Rank promotion animation (the old crest splits, the new crest rises).
- Marks fill with a pop; a flame grows with the weekly streak.
- Web Audio chimes (toggleable, off by default).
- Automatic export of `shipped` matches to `Banked.md` in the Obsidian vault under `data`, `school`, `social`, or `life`.
- **(R2)** The Victory screen lists where the LP came from (base, first win, placement, weekly goal) and explains 0 LP (cap, focus limit, sleep window). It stays under 3 seconds and any click or Enter skips it.

### Stage 5: Vitality & Balance (Section 4i)
- 70/30 pursuit vs self-care balance meter (`core/vitality.py`).
- 60 CP daily cap with care actions (+2 to +20 CP each); the Weekly Checkup's +10 CP is outside the cap.
- Balanced Week bonus: +20 LP for each Champion that met its goal when weekly CP share is 25% or more. **(R2)** Awarded when the week closes.
- 2-week overload detection (*"Heavy two weeks. Plan a rest day?"*) when CP share stays under 15%, offering a 1-tap rest day that grants a free shield and +10 CP.

### Stage 6: Stats & Weekly Checkup (Sections 4l & 4p)
- Stats page (`core/stats.py`): 12-week focus bars, calendar heatmap, time-of-day and weekday distribution, LP per Champion, outcomes, care share, and top Stuck blockers. **(R2)** Period and Champion filters; a table view for every chart.
- 7 Play Style classifications: *The Marathoner*, *The Balanced Monk*, *The Early Riser*, *The Night Owl*, *The Specialist*, *The Explorer*, *The Sprinter*.
- 4-step Weekly Checkup wizard (*Look → Reflect → Plan → Commit*) available Sunday 16:00 to Monday 23:59. Awards +10 CP outside the daily cap and pins the plan to Today.

### Stage 7: Deadlines & Real Life (Section 4q)
- Pace line calculator (`core/deadlines.py`): a plan line with 1 buffer day and a weekly pace. **(R2)** Each free win counts once.
- Busy days: weekly goals shrink with $\lceil \text{goal} \times \text{free\_days} / 7 \rceil$; streaks stay safe.
- Capacity warning when planned weekly matches exceed your capacity (default 10; Settings).
- Clash crunch mode: up to 14 days for one deadline. Other Champions freeze (no goals, nothing lost), the focus limit rises to 5 hours, and Clash Victory gives +50 LP.
- 7-day Recovery week after a Clash: 2x Care Points and 50% weekly goals.

### Stage 8: Seasons Lifecycle & Unlocks (Sections 4f, 4l, 4o)
- 3 seasons per calendar year (Dawn: Jan–Apr, Zenith: May–Aug, Dusk: Sep–Dec).
- Automatic season change check on launch.
- Activity-based resets: active Champions keep 60% LP (capped at Emerald IV, 2840 LP); light Champions keep 30%; inactive Champions reset to 0 LP. A yearly reset keeps 25% (capped at Gold IV, 1320 LP).
- Placement matches: first 5 wins after reset earn 2x match LP.
- Frozen historical snapshots saved to `season_snapshots` and `year_snapshots`.
- 8-card Season Recap and 12-card Year Wrapped story viewers. **(R2)** Recaps for any season by key (`/api/season/recap?key=2026-S3`).
- Unlock calendar (season theme, timer ring, mid-season event, victory animation, profile border, Finals) and milestone gems and titles at 10, 25, 50, 100, 250, and 500 lifetime focus hours.

### Stage 9: Codex & Polish (Sections 4g & 4h)
- 11-chapter Codex viewer (<kbd>?</kbd>) reading values from `config/rules.json`, with search and a Changelog.
- Automatic weekly JSON backup engine (`core/backup.py`) keeping the newest 12. Restore makes a safety backup first.
- Settings for shift, prime hours, bedtime, capacity, Obsidian vault folder, sound, and motion.
- NFC desk tag: **(R2)** a Shortcut opens `http://localhost:8080/start?champion=ID`, which opens the Start sheet for that Champion.

### Stage 10: iPhone & iCloud Sync (Section 4n)
- Conflict-free multi-device synchronization engine (`core/sync.py`). Mac writes to `mac.jsonl`, iPhone writes to `iphone.jsonl`.
- Read-only `summary.json` exporter written to iCloud Drive after every rebuild for iOS consumption.
- Specifications for the 4 Apple Shortcuts (*Start Match*, *Finish Match*, *Log Care*, *Quick Capture*). **(R2)** Phone events carry facts only (outcome, time, action); the Mac ledger computes every point.
- Trello helper (`core/trello.py`) to import cards from Trello "In Progress" lists as quests.
- PWA manifest (`static/manifest.json`), SVG icon (`static/icon.svg`), and iOS safe-area styling.
- **(R2)** The in-browser widget imitation was removed (section 0.4).

### Extra macOS Polish & Curve Verification
- **macOS Focus Mode Integration (`core/focus.py`):** runs the Shortcuts "Habit Arena Focus On" and "Habit Arena Focus Off" during matches (off by default).
- **Section 4m Curve Check (`core/curve_check.py`):** simulates a season with the real ledger and finds the closest tier scale (`--apply` writes it).
- **Menu Bar Quick Launch (`menubar.py`):** terminal companion that talks to the running app, so it uses the same rules.

---

## 4. Directory & File Map

```text
habit-arena/
├── config/
│   └── rules.json              # All numeric rules, LP curves, caps, prime hours, shifts, unlocks
├── locales/
│   └── en.json                 # Every user-facing word, glossary, Codex chapters
├── core/
│   ├── backup.py               # Checked backups (hourly when the log changed, thinned by age) and restore
│   ├── banked.py               # Obsidian vault Banked.md export
│   ├── clock.py                # (R2) Local time zone, UTC parsing
│   ├── codex.py                # Codex chapters with live numbers
│   ├── curve_check.py          # Section 4m season curve simulator
│   ├── database.py             # SQLite schema (version 2)
│   ├── deadlines.py            # Pace lines, busy days, Clash, recovery
│   ├── events.py               # Event log append and idempotent rebuild
│   ├── focus.py                # macOS Focus via Shortcuts
│   ├── guards.py               # Prime hours, bedtime, sleep window, inactivity
│   ├── ledger.py               # (R2) Every LP and CP point, computed from facts
│   ├── paths.py                # (R2) Data folders (HABIT_ARENA_HOME for tests and demos)
│   ├── profile.py              # (R2) One Champion's profile and season history
│   ├── promotions.py           # Rank promotion and mark checks
│   ├── queries.py              # The app state sent to the interface
│   ├── scoring.py              # Ranks, marks, mastery
│   ├── seasons.py              # Season life cycle, recaps, Year Wrapped, unlocks
│   ├── seasons_calc.py         # (R2) Season dates, keys, and reset math
│   ├── stats.py                # Stats, play styles, Weekly Checkup
│   ├── streaks.py              # Logical day and week, daily and weekly streaks, shields
│   ├── sync.py                 # iCloud Drive sync and summary.json
│   ├── tree.py                 # Skill trees and quick capture parser
│   ├── trello.py               # Trello In Progress card importer
│   └── vitality.py             # Balance meter, CP cap, overload card
├── events/                     # mac.jsonl, iphone.jsonl, summary.json (your data; not in git)
├── data/                       # habit_arena.db, rebuilt from events (not in git)
├── backups/                    # Backups (not in git)
├── shortcuts/
│   ├── README.md               # Apple Shortcuts recipes and Siri triggers
│   └── generate_shortcuts.py   # Shortcut definitions and test simulation
├── static/                     # (R2) The interface: see section 0.7
├── tests/                      # 45 test files, 287 tests; _sandbox.py keeps real data safe
├── menubar.py                  # Terminal quick launcher
├── run.sh                      # Start the app, or run the tests
├── server.py                   # HTTP server and API
├── SPEC.md                     # The build specification
├── DOCUMENTATION.md            # This file
└── README.md                   # Repository overview
```

---

## 5. The Core Mechanics (Scoring, Streaks, Vitality)

### Point Values Table (`config/rules.json`)
| Source | Value | Rule / Condition |
| :--- | :--- | :--- |
| **Win: Progress** | +20 LP | A match of 10 minutes or more |
| **Win: Shipped** | +35 LP | Something finished; includes the +15 Shipped bonus; exports to `Banked.md` |
| **Win: Stuck** | +10 LP | Counts as a win for streaks; the note goes to the blocker log |
| **First Win of Day** | +5 LP | Per Champion, once per logical day |
| **Weekly Goal Met** | +30 LP | Once per week, on the win that meets the goal |
| **Balanced Week** | +20 LP | For each Champion that met its goal, when the week's CP share is 25% or more |
| **Tree Node Done** | +40 LP | Once per finished skill tree node (not a match, not a win) |
| **Clash Victory** | +50 LP | Deadline delivered on time during a Clash |
| **Placements** | 2x LP | First 5 wins after a season reset |
| **Recall Break** | +2 CP | 5-minute break after a match, when finished |
| **Slept in my window** | +15 CP | Sleep within your window |
| **Workout / Run** | +20 CP | Physical exercise |
| **Meal, outside, or people** | +10 CP | Movement, a meal outside, or time with people |
| **Planned Rest Day**| +10 CP | Recovery rest day |
| **Shutdown note** | +5 CP | Written before bedtime |
| **Weekly Checkup** | +10 CP | Completed weekly review (outside the daily 60 CP cap) |

### When a win earns 0 LP (it still counts for streaks)
- **Daily LP cap:** the 4th and later wins on one Champion in one day.
- **Focus limit:** after 4 hours of focus in a day (5 hours during a Clash).
- **Sleep window:** the match started less than 1 hour before bedtime (morning shift 23:00, evening shift 01:30; Settings).

### Rank thresholds (Revision 2, ×1.32)
Iron 0 · Bronze 265 · Silver 660 · Gold 1320 · Platinum 1980 · Emerald 2840 · Diamond 3895 · Master 5080 · Grandmaster 5940 · Challenger 7390 LP. Iron to Diamond have 4 divisions with 4 marks each.

### Logical Boundaries
- **Day Boundary:** 04:00 local time. Hours from 00:00 to 03:59 belong to the previous day.
- **Week Boundary:** Monday 04:00 local time.
- **Weekly Streak:** The primary streak. Grows every week the Champion's goal is met; the current week never breaks it.
- **Daily Streak:** Secondary streak. Covered by shields when a day has zero wins.

---

## 6. iPhone & iCloud Sync (Section 4n)

### Two-Way Event Sourcing Workflow
1. **At the Desk (Mac):**
   - Work is logged into `events/mac.jsonl`.
   - SQLite updates and exports `summary.json`.
2. **Away from Desk (iPhone):**
   - The user runs one of the 4 Apple Shortcuts.
   - The shortcut appends one JSON line to `iCloud Drive/HabitArena/events/iphone.jsonl`. Settings → iPhone shows the exact line for each Shortcut.
   - The shortcut starts an iOS timer or logs self-care.
3. **Reconciliation:**
   - When the Mac app starts, refreshes, or syncs (`/api/sync/pull`), it reads `iphone.jsonl`, applies new events, runs the ledger, and exports a fresh `summary.json`.
4. **NFC desk tag or iPhone browser:** start the server with `./run.sh --lan`, then open `http://<your-mac-name>.local:8080/start?champion=ID`.

---

## 7. How to Run the Application

### Option A: Complete Web App (Recommended)
```bash
cd habit-arena
./run.sh
```
The server starts at **`http://localhost:8080`** and the browser opens. The first start after Revision 2 rebuilds the database from your events (a second or two).

Other forms:
```bash
./run.sh test     # run the 92 automated tests
./run.sh --lan    # also allow your iPhone on the same Wi-Fi
```

### Option B: Python Server Directly
```bash
cd habit-arena
python3 server.py 8080
```

### Option C: Menu Bar / Terminal Quick Launch
```bash
cd habit-arena
python3 menubar.py
```
Shows the weekly streak, the running match, and lets you start or finish a match or log self-care with one key. It talks to the running app, so start `./run.sh` first.

---

## 8. Automated Test Suite & Verification

26 test files cover the formulas, boundaries, the ledger, and end-to-end flows. Every run uses a temporary data folder and UTC time (`tests/_sandbox.py`), so tests never touch your real events.

```bash
cd habit-arena
./run.sh test
```

**Output:**
```text
Ran 287 tests

OK
```

Revision 2 test additions: `tests/test_revision_engine.py` (local day boundary, open week, ledger caps and bonuses, Balanced Week timing, CP cap, season carry-over and placements, settings that never rewrite the past, deadline match counting, quick capture, iPhone pull) and `tests/test_api_flow.py` (start, finish, cancel, and victory over HTTP). Revision 3 adds `tests/test_undo.py` and the HTTP undo tests.

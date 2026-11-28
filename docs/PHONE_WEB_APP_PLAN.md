# Habit Arena on the phone: the web app plan (every feature, phone first, alerts)

Status: **plan, not built.** Written November 27, 2026.
Owner: Will. Builder: Claude.

Read this together with `docs/CLOUDFLARE_SYNC_PLAN.md`, which covers the address, the sync,
the encryption and the security. This file covers what the phone app does, how it looks, how it
runs the rules, and how it sends alerts. Section 11 lists what this plan changes in the sync plan.

Project rules still apply (`CLAUDE.md`):
- Numbers go in `config/rules.json`. Words go in `locales/en.json`.
- The event log is the source of truth.
- Tests come first. Commit after every working step.
- Ask before adding anything that is not in `SPEC.md`. Approving this plan adds it to SPEC as section 4v.

---

## 0. The plan in one minute

1. **Every feature, from one rule book.** The phone runs **the same Swift engine as the Mac**, compiled to WebAssembly (Wasm), a format a web page can run. The phone then:
   - follows the same rules as the Mac
   - gets LP, ranks and Embers right away
   - keeps working when the Mac is off

   A small test build (spike S1) must pass first. If it fails, the fallback is in section 3.4.
2. **Phone-first screens.**
   - A tab bar at the bottom with Today, Champions, Match, Season and More.
   - Big buttons that a thumb can reach, sheets that rise from the bottom, and a full-screen match timer.
   - The archived web app (`archive/web/static`) already draws every page from the same data. Its code is the starting point, rebuilt for a phone screen.
3. **Alerts when a timer ends.**
   - Web push works for apps added to the Home Screen.
   - A tiny alarm clock on Cloudflare (a Durable Object alarm, free) sends "Match complete" at the end time, even when the phone is locked.
   - Both are on the free plan, so the cost stays $0.
4. **The order of the build.** First four short spikes (small test builds) prove the risky parts. Then the match timer and alerts ship. The rest of the pages follow, one by one.

---

## 1. Goal and what "done" means

**Goal.** Will can use Habit Arena fully from his iPhone, with or without the Mac:
- start, pause and finish matches
- log care, quests, mood and captures
- see every page
- change settings
- get an alert when a match or a break ends

The phone shows the same numbers as the Mac.

**Acceptance criteria**

| # | Criterion | How it is checked |
|---|---|---|
| A1 | Every Mac feature is on the phone, adapted, or listed as Mac-only with a reason (section 4) | The parity table: Will signs it off |
| A2 | The phone engine gives the same results as the Python engine on every contract case and command script | `./build.sh wasm-parity`: PASS |
| A3 | A match started on the phone, with the Mac off, gives the same LP the Mac shows after it syncs | End-to-end test on staging with the demo case |
| A4 | An alert arrives on the locked iPhone within 10 s of the match's end time | On-device check, 5 tries out of 5 |
| A5 | No alert comes after a pause, a finish or a cancel | Worker tests, plus the on-device check |
| A6 | Opening the app shows Today within 3 s from the Home Screen (after the first install) | Measured on Will's iPhone |
| A7 | Every tap target is at least 44 × 44 points. Nothing is hidden by the notch or the home bar. | Screenshot review at the iPhone sizes in section 5.6 |
| A8 | All checks in `CLOUDFLARE_SYNC_PLAN.md` section 16 still pass | Test suite |

**One end-to-end check that proves it:**
1. Turn the Mac off.
2. On the phone, start a 10-minute match and lock the phone.
3. The alert comes at 10:00.
4. Tap it, log Shipped, and see the LP and the Victory moment.
5. Turn the Mac on. It shows the same LP and rank within 30 s.

**Out of scope**
- An App Store app.
- Android.
- Other users.
- Home Screen widgets: a web app can't make them. Scriptable can keep its widget (section 9.4).
- Live Activities and the Dynamic Island: only native apps get them.

---

## 2. What the Mac app has today (the inventory)

Gathered from the code on November 27, 2026.

**The engine (ArenaCore, about 9,800 lines of Swift)** answers two kinds of calls:
- **Writes:** `perform(path, body)` takes one of **56 commands**, for example `/api/matches/start`, `/api/care/log`, `/api/tasks/complete`, `/api/shop/claim`, `/api/schedule/apply` and `/api/actions/undo`.
- **Reads:**
  - `state`
  - `shop`
  - `stats(period, champion)`
  - `recap`
  - `schedule(week)`
  - `wellbeing(week)`
  - `deadlinePlan`
  - `profile(id)`
  - `seasonHistory`
  - `unlocks`
  - `codex`
  - `campaign`
  - `seasonRecap`
  - `yearWrapped`
  - `summary`

These are the same JSON shapes the retired web app used.

It depends on Foundation, SQLite (`CSQLite`, the Mac's own copy) and zlib (`CZlib`, used for the sealed season content).

**The Mac app's pages and moments:**
- Today
- Champions, with profiles and skill trees
- Season: Story, Legends, World
- Deadlines: Clash, Busy days, the forecast
- Schedule, with the healthy-week check
- Rewards: Embers, the Wishlist, World projects
- Stats
- Codex
- Settings
- The running match (Arena)
- Match Found
- Victory and promotion
- The Recall break and the free break, with painted scenes and music
- The Weekly Checkup
- The Season Recap and Year Wrapped stories
- Sheets for every form

**Mac-only things:**
- The menu bar panel
- The Dock tile
- Global shortcuts (Capture over any app)
- Shortcuts actions
- macOS Focus during a match
- Time Machine and backups
- Notifications for: match done, recall done, checkup open

---

## 3. The big decision: where the phone runs the rules

### 3.1 The options

| Option | How | Same rules as the Mac | Works with the Mac off | Work | Risk |
|---|---|---|---|---|---|
| **A. The Mac computes, the phone only writes events** (today's sync plan) | The phone writes raw events. It shows the Mac's last summary. | No. The phone must build events by hand. | Only partly: LP and rank wait for the Mac. | Small | Medium: the phone builds events without the engine's checks (P1, P2) |
| **B. The same Swift engine in the phone (Wasm)** | ArenaCore is compiled to Wasm and runs in a Web Worker (a background thread) on the phone | Yes, the same code | Yes, fully | Medium | Medium: Swift on Wasm is young, so it is proven first (S1, S2) |
| C. The engine runs on Cloudflare | The engine runs in the Worker | Yes | Yes | Medium | **High**: Cloudflare must read your data, which breaks end-to-end encryption |
| D. Rewrite the engine in JavaScript | A third engine | Only through parity tests | Yes | Large | High: a third copy of every rule |

### 3.2 Choice: B, with A as the fallback

The reasoning, from first principles:
- The rules are the product. Every copy of a rule is a place for the copies to disagree.
  - P1 ("one rule, many doors") and P3 ("Python and Swift disagree") cost real bugs.
  - B adds no new copy: the phone runs the very code that the parity tests already check.
- B keeps end-to-end encryption. The phone decrypts and computes locally, and Cloudflare still sees only scrambled data.
- B gives instant results: Victory with the LP counting up, promotions and Ember balances, all on the phone.

The facts behind B:
- Since Swift 6.2, swift.org ships Swift SDKs for Wasm, so the engine's Swift code can be cross-compiled into a Wasm module.
- Real apps ship this way: in June 2026 the Swift.org blog covered how Goodnotes put its app on the web with Swift and WebAssembly.
- The tooling is still young. Foundation on WASI (the system interface Wasm uses) gets regular fixes, and some C headers need extra build flags. For example, WASI has no real `mmap`, so the build must turn on a small emulation of it. This is why S1 comes first.

### 3.3 What B needs from the engine (spike S1 confirms each one)

| Need | Plan |
|---|---|
| SQLite in Wasm | A C target with SQLite's public-domain source, built only for Wasm. The database lives in memory and is saved with `sqlite3_serialize` to IndexedDB (the browser's database), so the next open skips the full replay. |
| zlib in Wasm | Same: a C target with zlib's source, built only for Wasm. Or the browser's `DecompressionStream`, through a small bridge. |
| Time zones (the 04:00 day line, local days) | Check if Foundation on WASI knows `America/Los_Angeles`. If not, the JavaScript side hands over the offsets through `Intl`, or a small time-zone data file ships with the app. |
| Files | The engine reads `events/*.jsonl` and `config/`, `locales/` and `content/`. In Wasm, these come from a memory file system that the JavaScript side fills. |
| New event lines | `perform` appends to `events/web.jsonl` in the memory file system. The JavaScript side reads the new lines and puts them in the outbox. |
| Automatic writes | List every place where the engine writes an event without a tap (a season change, a recap marked seen, and so on). On the phone these stay off, unless the event's ID is fixed (the same on both devices), so a second copy merges as a duplicate. Only the Mac makes them. |
| Size | Budget: at most 8 MB compressed (brotli), downloaded once and then cached. If Foundation is too big, the engine moves to `FoundationEssentials` on Wasm (`#if os(WASI)`). |
| Speed | Budget: replaying a year of events in under 1.5 s on Will's iPhone, and one action in under 150 ms. Opening from the saved database: under 0.5 s. |

### 3.4 The fallback, if S1 or S2 fails

Option A with a short list of actions:
- Match start, pause, resume and finish (with the outcome)
- Care
- Quest done
- Capture
- Mood
- Undo of the last action

Each one builds its event through a JavaScript copy of one command, with a parity test per command
against Python. The other pages are read-only, from the Mac's summary, with "updated when your Mac
syncs". The screens in section 5 stay the same, so the work on them is not lost.

---

## 4. Feature parity: every Mac feature, on the phone

**Same**: works as on the Mac. **Adapted**: the same result, shaped for a phone.
**Mac-only**: stays on the Mac, with the reason.

| Area | Feature | Phone | Notes |
|---|---|---|---|
| Today | Main Quest hero, first step, Start match | Same | The hero card at the top. Start match is a wide gold button in the thumb zone. |
| Today | The quest list (add, edit, complete, reopen, archive, set the Main Quest) | Adapted | Swipe right to complete, swipe left for more. Long press to edit. A sheet for adding. |
| Today | Vitality: care buttons (3 by hand), CP today, the balance | Same | Three big buttons. Automatic care shows its note. |
| Today | Mood, at the end of the day | Same | A 5-face row and a sheet |
| Today | Overload card, schedule notices, rest-day notice | Same | |
| Capture | Quick capture with `#champion` and dates | Adapted | A **+** button floats above the tab bar. One field, smart parsing as on the Mac. |
| Match | Match Found ring, then Accept | Adapted | A full-screen sheet, with a tap to Accept |
| Match | The running match (Arena): timer, quarters, stage art, pause, finish, cancel | Adapted | A full-screen, dark, portrait ring with the time and the Champion's magic. The screen stays on (Screen Wake Lock). |
| Match | Outcome (Shipped, Progress, Stuck), notes | Same | A bottom sheet with three big choices |
| Match | Victory, LP counting up, marks, promotion | Same | Portrait layout, the same moments |
| Break | Recall break and free breaks: scene, timer, Done, Skip, Hide | Adapted | Painted scene image plus light canvas motion (no Metal shaders) |
| Break | Break music, mute, volume | Adapted | ArenaSound in Wasm into Web Audio, or pre-rendered loops (decision O4). It plays only while the app is open (iOS stops page audio in the background). |
| Champions | Roster: crest, rank, marks, weekly goal, streak | Same | A 2-column grid of medallions |
| Champions | Profile: skill tree, quests, charts, history, mastery path | Adapted | One column. The skill tree scrolls sideways, with pinch to zoom. |
| Champions | Create and edit Champions and nodes | Same | Sheets |
| Season | Overview, rules, unlocks, milestones, history | Same | Tabs at the top of the page |
| Season | Story, Legends, World | Same | Full-width cards |
| Season | Season Recap and Year Wrapped stories | Same | Stories already fit a phone: tap left or right, hold to pause |
| Deadlines | Pace, capacity, Clash, Busy days, forecast, what-if | Adapted | The forecast becomes a 14-day strip that scrolls sideways |
| Schedule | Two-week shift editor, preview, healthy-week check, Save, suggestions | Adapted | One day per row, with AM/PM/full/off as a segmented control. The preview sits under it. |
| Rewards | Embers, Wishlist (add, fund, claim), World projects | Same | Claim keeps its moment |
| Stats | Period and Champion filters, four tiles, charts with tables | Adapted | Filters as chips. Charts fill the width. Tap a bar for its numbers. |
| Codex | Rules with live numbers, search, changelog, propose a change | Same | |
| Weekly Checkup | The wellbeing check and its steps | Same | Full-screen, one step at a time |
| Settings | Work and sleep, Today view, links, notifications, sound | Adapted | Device settings (sound, alerts, haptics) stay on the phone. Shared settings are events, as on the Mac. |
| Settings | Where your data lives, safety copies, writer switch, Trello key | **Mac-only** | Files, Time Machine, Git and the Trello key live on the Mac (sync plan 5.8) |
| Undo and redo | Undo toast after each action | Same | A snackbar above the tab bar, for 6 s |
| Trello import | Import cards | **Mac-only** | The Trello key never leaves the Mac |
| Backups | Create, restore, snooze | **Mac-only** | The phone shows the last backup's date (read-only) |
| Menu bar, Dock tile, global shortcut | | **Mac-only** | The phone's answer: the Home Screen icon plus alerts |
| macOS Focus during a match | | **Mac-only** | The phone tip: "Turn on a Focus" (iOS doesn't let web apps set one) |
| Shortcuts actions, NFC tags | Start match, log care from Siri or a tag | **Decision O6** | iOS opens such links in Safari, not in the Home Screen app. Options: keep Scriptable for Siri and NFC, or a signed one-tap link that a Shortcut calls (section 9.5). |
| Notifications | Match done, break done, checkup open | **Better on the phone** | Web push (section 7) |

Before phase P3, Claude checks this table against the code once more (a scripted list of every
`perform` path and every read call that the Mac UI uses), so nothing is missed.

---

## 5. Phone-first design

### 5.1 Principles

1. **The thumb zone.** The main action of every screen sits in the bottom third. The top holds only what you read.
2. **One task per screen.** Forms are sheets that rise from the bottom. They close with a swipe down or a Done button.
3. **At least 44 × 44 point tap targets**, with 8 points between them.
4. **Fast first.** Show the last state at once (grey "updating" label), then fresh numbers.
5. **Dark by default, art deco** (navy, gold, teal), from the Mac's design tokens. Season looks come from the engine, as on the Mac.
6. **Calm motion.** Big moments (Victory, promotion) keep their animation. Everything else moves little. Reduce Motion is respected.
7. **Same words.** Every word comes from `locales/en.json` (`web.*` plus the shared keys). No new names for things.
8. **Readable.** Body text at 17 pt, never below 13 pt. Contrast at least 4.5:1. VoiceOver labels on every control.

### 5.2 Navigation

```
 ┌───────────────────────────────┐
 │  status bar (safe area)        │
 │  Page title          [avatar]  │
 │                               │
 │        page content            │
 │        (scrolls)               │
 │                    ( + )       │  <- Capture, floats above the tab bar
 ├───────────────────────────────┤
 │ Today Champions [MATCH] Season More │  <- tab bar; Match is the big center button
 └───────────────────────────────┘
```

- **Today:** the home screen.
- **Champions:** the roster, then a profile.
- **Match:** the big center button.
  - With no match running, it opens Match Found for the Main Quest's Champion, or a picker if there is no Main Quest.
  - During a match, it opens the running match, and the button shows the time left.
- **Season:** the campaign hub.
- **More:** Stats, Deadlines, Schedule, Rewards, Codex, Weekly Checkup and Settings.
- **Deep links inside the app:** `#/today`, `#/champion/<id>`, `#/match`. Tapping an alert opens the right one.

### 5.3 The key screens (wireframes)

**Today**
```
 Today · Thu Nov 27             🔥 81
 ┌ Main Quest ─────────────────┐
 │ Write one PRD teardown      │
 │ First step: outline 3 cuts  │
 │ [ ▶  Start match · 25 min ] │   <- gold, full width
 └─────────────────────────────┘
 Up next                    + Add
  ○ Watch lecture 12 ★
  ○ Practice quiz 1
 Vitality              15% care
  [🏃 +20] [👥 +10] [🌙 +15]
 Mood tonight   😞 🙁 😐 🙂 😄
```

**The running match** (full screen, dark, portrait)
```
          Deep Learning
        ┌───────────┐
        │  18:42    │   <- big ring, Champion magic, quarter marks
        └───────────┘
      Write one PRD teardown
   [ ❚❚ Pause ]   [ ✓ Finish ]
         Cancel match
```

**The break**
```
   (painted scene, slow motion)
         Recall · 03:25
   ───────●─────────
   [Skip]  [Hide]  🔊 ───●──
```

**Outcome sheet:** three tall buttons (Shipped, Progress, Stuck), a note field, and Log. Then Victory.

### 5.4 Interaction details

| Item | How |
|---|---|
| Swipe actions | Complete is right, more is left, on quests and wishes. A button does the same thing, for VoiceOver. |
| Haptics | iOS Safari has no vibration API, so there are none. Sound and motion give the feedback. |
| Sounds | The app's chimes (ArenaSound or pre-rendered), on the device's own sound setting, after the first tap (an iOS rule) |
| Keyboard | Capture opens with the keyboard up and the field focused. Return saves. |
| Pull to refresh | On Today and Season. It runs a sync now. |
| Offline | A grey banner: "Offline: actions will send when you're back", or the sync plan's rules |
| Loading | A skeleton of the page while the engine opens (under 0.5 s from the saved database) |
| Errors | The engine's own refusal words (for example "That care counts by itself"), in a toast |

### 5.5 Design review before code

Phase P2 makes clickable mockups of Today, Match, Break, Champions, a profile, Season, Stats and Settings
on a design canvas. Will reviews them before any screen is coded. This is the cheapest place to change
your mind.

### 5.6 Screen sizes to check

- iPhone 17: 402 × 874 points
- iPhone 17 Pro Max: 440 × 956 points
- iPhone SE size: 375 × 667 points, the smallest

Both portrait and landscape are checked. Landscape is allowed but not designed for (portrait first).

---

## 6. Architecture of the phone app

```
 Phone (Home Screen web app, arena.willatran.com)
 ┌──────────────────────────────────────────────────────────┐
 │ UI (main thread): pages, sheets, timer ring, alerts UI    │
 │    │  api("/api/...") ── same calls as the old web app    │
 │    ▼                                                      │
 │ Engine Worker (Web Worker): ArenaCore.wasm                │
 │    - memory file system: events/*.jsonl, rules, words     │
 │    - in-memory SQLite (saved to IndexedDB)               │
 │    - perform(path, body) → new lines in events/web.jsonl  │
 │    │                                                      │
 │ Sync Worker: outbox, pull, encrypt/decrypt (Web Crypto)   │
 │ Service Worker: app files cache, push → notification      │
 └──────────────────────────────────────────────────────────┘
            │ HTTPS (sync plan: tokens, encrypted envelopes)
            ▼
 Cloudflare Worker + D1 (events) + Durable Object "Alerts" (push alarms)
            ▲
            │
 Mac app (same engine, native)
```

**The API shim.** The old web app calls `get("/api/state")` and `post("/api/care/log", body)`. On the
phone, those calls go to the Engine Worker:
- POST goes to `perform`.
- GET goes to the matching read function, through a fixed table with one line per route.

So the page code from `archive/web/static/js/views/*.js` can be reused. Its look is rebuilt for the phone.

**Gap list.** Mac features added after the web app was retired (November 23) need new page code.
These include:
- the Arena redesign
- break themes
- the deadline forecast
- the wellbeing views
- the care changes
- the phone settings

P0 makes this list from `git log` since the retirement.

**Startup**
1. Show the cached app.
2. Load the saved database from IndexedDB (fast).
3. Fetch new events after the last `seq`, decrypt them and apply them.
4. Show fresh numbers.

**An action**
1. The UI calls the shim.
2. The engine checks and writes (under 150 ms).
3. The UI updates.
4. The outbox sends the new line, encrypted.
5. If the action starts, pauses, resumes or ends a match, the alerts are updated (section 7).

**Two devices, one log.** The phone writes only `events/web.jsonl`, and the Mac writes only its own
file. Both engines read all the files, so both compute the same state. Same-moment conflicts (two
matches started at once) follow the engine's existing two-device rules, already covered by the
`two-devices` contract case.

---

## 7. Alerts: "Your match is done", on a locked phone

### 7.1 What is possible on iOS (checked November 2026)

- An app added to the Home Screen can ask for permission to send alerts. iOS shows the question only after a direct tap, for example on a "Turn on alerts" button.
- Since iOS 18.4, Home Screen web apps support Declarative Web Push. iOS shows a message in this format by itself, without running the app's code. Apple also relaxed its penalty for "silent" pushes for this format, because every such message is sure to show.
- The alerts work with Focus. You choose when and where they come.
- Delivery: Apple's push service tries again the next time the phone is on and online. If it still can't deliver, it drops the alert for good.
- A web page can't schedule an alert for later by itself. A server must send it at the right time. That is the job of the Cloudflare alarm.
- Screen Wake Lock (keeping the screen on) works in Home Screen web apps since iOS 18.4. iOS 27 added nothing new for web apps.

### 7.2 Design

| Part | Choice |
|---|---|
| Sender | A Durable Object (a small Cloudflare program with its own storage), called `Alerts`. The free plan includes SQLite-backed Durable Objects. |
| Timing | The object keeps a small table of due alerts. A Durable Object can have only one alarm at a time, so it always sets its alarm to the next one. Alarms run at least once and are retried if they fail, so each alert has an ID and is sent only once. |
| Schedule an alert | `POST /api/v1/alerts {id, fire_at, kind, sealed}`. The device that starts the match sends it. Pause and finish cancel it (`DELETE /alerts/:id`). Resume schedules it again with the new end time. |
| Which device | Both. The Mac also schedules phone alerts for matches started on the Mac, so the phone tells you when you are away from your desk. It is a setting, on by default. |
| Kinds | `match_done`, `match_last_minute` (off by default), `break_done`, `checkup_open` (Sunday evening, as on the Mac) |
| Message | Title "Match complete", body "Tap to log how it went". No names: the server can't read your data. |
| Names, if wanted | Optional (O8): the message also carries `sealed`, the Champion name encrypted with your key. The service worker decrypts it and shows "Deep Learning · 25:00 done". This needs the classic push path (service worker code), not the declarative one. |
| Format | Declarative Web Push (iOS 18.4+), with a classic service worker `push` handler as backup |
| Keys | VAPID keys (the web push sender's ID). The private key is a Worker secret, made on the Mac and never printed. |
| Tap | Opens the app at `#/match` with the outcome sheet. If the match was already logged, it opens Today. |
| Badge | The app icon shows 1 while a finished match waits for its outcome, through the Badging API |
| In the app | If the app is open at the end time, the in-app chime and sheet show. The push may also arrive, and iOS shows it. That is fine. |

### 7.3 Edge cases for alerts

| Case | What happens |
|---|---|
| A pause just before the end | The pause cancels the alert. If the alarm already ran, the outcome sheet notes "paused at 25:00". |
| Phone off or offline at the end time | iOS delivers when the phone is back online, or drops the alert. The app shows the result when opened anyway. |
| A Focus is on | The alert waits, unless Will allows Habit Arena in that Focus (checklist step) |
| Permission said "Don't Allow" | iOS won't ask again. Settings shows how to turn alerts on in iOS Settings. |
| A new phone, or the app deleted and added again | A new push subscription. The old one gets "gone" from Apple and is deleted. |
| The alarm runs twice (at least once) | The alert ID was marked sent, so the second run sends nothing |
| Clock difference | `fire_at` comes from the match's start time plus its length, checked against the server's clock (sync plan clock rule) |
| Free plan use | About 20 alarm runs a day, against 100,000 Durable Object requests a day |

---

## 8. Data on the phone

| Store | What | Size (a year) |
|---|---|---|
| IndexedDB `events` | All event envelopes, encrypted, as in D1 | About 30–60 MB |
| IndexedDB `db` | The saved SQLite database, encrypted with the data key | About 5–20 MB |
| IndexedDB `outbox` | Unsent lines | Small |
| Cache Storage | The app's files, fonts, `ArenaCore.wasm`, painted break art | About 15–30 MB |

- Home Screen web apps keep their storage. Safari's 7-day deletion rule doesn't apply to them, as the sync plan notes.
- The app asks for persistent storage (`navigator.storage.persist()`).
- If iOS ever clears the storage, the phone downloads everything again from D1. Nothing is lost.
- The first download of a year of events: about 30–60 MB, once, on Wi-Fi. The app asks before using mobile data for it.

---

## 9. Sound, scenes and the system edges

### 9.1 Break music on the phone (decision O4)
- **Option 1:** ArenaSound in Wasm renders the music live into Web Audio, the same as the Mac (endless, no seams). Spike S4 measures the processor cost on the iPhone.
- **Option 2:** pre-rendered 10-minute pieces per theme, made by `arena-sounds` and played in a loop. Simpler, but bigger files and a loop point.
- Either way, iOS stops page audio when the screen locks or the app leaves the screen. The music plays only while you look at the break.

### 9.2 Break scenes
- The painted art (PaintBank images) appears as layers, with light canvas motion: petals, waves, snow.
- No Metal shaders on the phone. A WebGL version can come later if wanted.

### 9.3 Keeping the screen on
Screen Wake Lock is on during a match and a break, and off at the end.

### 9.4 Home Screen widget
- Web apps can't make widgets.
- Scriptable's widget can stay and read `summary.json` from iCloud (the Mac keeps writing it), with its live timer (applyTimerStyle).
- Optional, decision O7.

### 9.5 Siri, Shortcuts and NFC (decision O6)
- iOS opens a web link in Safari, not in the Home Screen app. A Safari tab has its own storage, without your key.
- Choice 1: keep Scriptable for Siri and NFC. It writes through iCloud, as today.
- Choice 2: a Shortcut calls a signed, one-use link on the Worker. That needs a token stored in Shortcuts, which is less safe.
- Claude's pick: Choice 1.

---

## 10. Security changes (on top of the sync plan)

| Change | Why | Guard |
|---|---|---|
| CSP adds `'wasm-unsafe-eval'` to `script-src` | Safari needs it to start a Wasm module | Wasm only from our own origin. No other code paths. |
| More data on the phone (the whole log) | The engine needs it | Stored encrypted. The key can't be read out of the browser. iPhone passcode and Face ID unlock (O3). |
| The push subscription endpoint is stored in the Durable Object | To send alerts | It is not a secret on its own (VAPID guards sending), but it is never logged and is deleted on unpair |
| VAPID private key | To sign pushes | A Worker secret only |
| Alert messages | Apple's push service sees them | Generic text. Names only sealed (O8). |
| The engine in a Web Worker | Isolation | Messages between threads are checked (a list of allowed routes, the same table as the shim) |

The threat table and the tests of `CLOUDFLARE_SYNC_PLAN.md` section 5 still apply in full.

---

## 11. What this plan changes in the sync plan

1. **The summary upload becomes optional.** The phone computes its own state.
   - The Mac keeps writing `summary.json` to iCloud for the Scriptable widget (O7).
   - It uploads a summary only if the fallback (option A) is used.
2. **The phone downloads the whole log once** (section 8), not only today's events.
3. **The phone writes `events/web.jsonl` through the engine**, not by building lines by hand.
4. **New routes:** `/api/v1/alerts` (POST, DELETE), `/api/v1/push/subscribe` and `/api/v1/push/unsubscribe`.
5. **The CSP changes** as in section 10.
6. **Offline on the phone:** with the engine on the phone, logging could work offline too (the outbox sends later). Will chose "connect to log" for the phone. That stays the default. Changing it later is a setting (O2).

---

## 12. The build: spikes first, then phases

### 12.1 Spikes (small test builds that answer one question each)

| Spike | Question | Done when | If it fails |
|---|---|---|---|
| **S1. Engine to Wasm** | Does ArenaCore build for Wasm with SQLite and zlib, and give the same answers? | `swift build --swift-sdk <wasm>` builds. `arena dump` on the demo case under WasmKit matches the native output byte for byte. The automatic-write list is done. | Fall back to option A (3.4) |
| **S2. Speed and size on the iPhone** | Is it fast and small enough in Safari on Will's phone? | The section 3.3 budgets are met on a test page at `arena-staging` (demo data only) | Try FoundationEssentials, then `-Osize`, then fall back to A |
| **S3. Alerts end to end** | Does a Durable Object alarm send a push that reaches the locked iPhone? | 5 out of 5 alerts within 10 s, with declarative and with classic payloads | Classic only. If both fail, in-app only, and Scriptable notifications stay. |
| **S4. Home Screen basics** | Do wake lock, storage persistence, audio after a tap, the camera (pairing) and Face ID (passkey) work in the installed app? | Will's on-device checklist passes | Adjust the screens that depend on it |

These merge with phase 0 of the sync plan (its hello-world Worker), so Will tests on his phone only once.

### 12.2 Phases

| Phase | Builds | Done when |
|---|---|---|
| P0 | The gap list (Mac features since November 23), the route table for the shim, the parity table checked against the code | Will signs off the parity table |
| P1 | `./build.sh wasm` and `wasm-parity`: the engine for Wasm, run on every contract case and command script | `wasm-parity` PASS, plus `verify` and the Python suites still PASS |
| P2 | Mockups of the key screens (5.5) | Will approves them |
| P3 | The app shell: tab bar, the shim, the Engine Worker, IndexedDB, the service worker, the pairing (from the sync plan) | Opens on staging with the demo case in under 3 s, on Will's phone |
| P4 | **Match first:** Match Found, the running match, pause, finish, outcome, Victory, wake lock, alerts (S3's code made real) | The end-to-end check of section 1, on staging |
| P5 | Today, Capture, Vitality, mood, undo | All actions give the same state as the Mac, on staging |
| P6 | Champions, profile, skill tree, Rewards, Stats | Screenshot review at the 3 sizes |
| P7 | Season, stories, Deadlines, Schedule, Codex, Weekly Checkup, Settings | The same |
| P8 | Break: scenes, music (O4), mute and volume | On-device check |
| P9 | Migration and switch-over (sync plan section 12), then 7 days next to Scriptable | `relay-verify` PASS, and Will's daily checks |
| P10 | Review: security tests, accessibility pass, docs, the error patterns | Will says the phone app replaces Scriptable |

Each phase:
- Tests come first.
- One commit per working step.
- STATUS, SPEC and ERROR_PATTERNS are updated.
- Claude asks before every deploy.

---

## 13. Tests

| Layer | Test | Tool |
|---|---|---|
| Engine | The same contract cases, command scripts and fuzz runs on the Wasm build, compared with Python | `./build.sh wasm-parity` (WasmKit, which is part of the Swift toolchain, and Node) |
| Shim | Every route in the table answers. Unknown routes are refused. GET is never sent to `perform`. | Node tests |
| Sync | Two engines (Mac native and phone Wasm) on the same log give the same `state` after each step of a script | A new commands script: `two-engines.json` |
| UI | Each page at 3 sizes, light and dark season looks, screenshots reviewed | Playwright with WebKit, on the Mac (`./build.sh phone-shots`) |
| UI | No `innerHTML`, labels on every control, 44 pt targets | A lint script plus the screenshot review |
| Alerts | Schedule, cancel, resume, a double run, an expired subscription | Worker tests with a fake push service |
| Device | Install, pair, Face ID, a match with the phone locked, an alert, offline, storage after 8 days | Will's checklist, at the end of phases P3, P4 and P8 |
| Speed | Open time, action time, memory | Measured on the iPhone and written in STATUS |

None of these tests uses Will's real data. Staging uses the demo case only.

---

## 14. Risks

| Risk | Chance | Effect | Plan |
|---|---|---|---|
| Swift on Wasm misses a Foundation piece the engine uses | Medium | High | S1 first, `#if os(WASI)` small replacements, or option A |
| The Wasm file is too big or too slow | Medium | Medium | S2 budgets, FoundationEssentials, the saved database, or option A |
| Automatic writes happen twice (Mac and phone) | Medium | High | The S1 list, phone automatic writes off, fixed IDs, a two-engines test |
| iOS changes web push | Low | Medium | Classic and declarative payloads, plus the in-app timer |
| Alerts held by Focus | Certain, sometimes | Low | A checklist step: allow Habit Arena in Focus |
| The first download is large on mobile data | Low | Low | It asks first, and prefers Wi-Fi |
| The web app's old page code doesn't match the Mac's newer features | Certain | Medium | The P0 gap list, then new code for each gap |
| Too much work at once | Medium | Medium | Match and alerts ship first (P4). The other pages come one by one. |

---

## 15. Decisions for Will

| # | Question | Claude's pick |
|---|---|---|
| O1–O6 | The six questions in `CLOUDFLARE_CHECKLIST.md` | As listed there |
| O2 | The phone without internet: "Connect to log" (your choice), or log offline and send later? | "Connect to log", for now |
| O4 | Break music on the phone: live (ArenaSound in Wasm) or pre-rendered loops? | Live, if S2 shows the cost is small |
| O6 | Siri, Shortcuts and NFC: keep Scriptable for them, or a signed link? | Keep Scriptable |
| O7 | Keep the Scriptable Home Screen widget with its live timer? | Yes |
| O8 | Champion names in alerts (sealed, decrypted on the phone)? | Yes |
| O9 | Alerts for matches started on the Mac? | On |

(The numbers continue the sync plan's list. O2 here replaces nothing there.)

---

## 16. Sources (checked November 27, 2026)

- Swift SDKs for Wasm (Swift 6.2+): https://swift.org/documentation/articles/wasm-getting-started.html
- Swift for Wasm, June 2026 (Goodnotes on the web): https://forums.swift.org/t/swift-for-wasm-june-2026-updates/87820
- Swift for Wasm, May 2026 (Foundation on WASI fixes): https://forums.swift.org/t/swift-for-wasm-may-2026-updates/86981
- A Wasm build error (mmap emulation): https://swiftpackageindex.com/builds/A66FDDD3-BDDC-4DD8-B82F-E5A8710660A1
- Durable Objects on the Workers Free plan, and alarms: https://developers.cloudflare.com/durable-objects/release-notes/ and https://developers.cloudflare.com/durable-objects/api/alarms
- Durable Objects pricing (free limits): https://developers.cloudflare.com/durable-objects/platform/pricing
- Web push for Home Screen web apps: https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/
- Sending web push (delivery rules): https://developer.apple.com/documentation/usernotifications/sending-web-push-notifications-in-web-apps-and-browsers
- Declarative Web Push: https://webkit.org/?p=16535 and https://aimtell.com/blog/state-of-declarative-web-push-2026
- What changed for web apps by iOS version: https://www.mobiloud.com/blog/progressive-web-apps-ios

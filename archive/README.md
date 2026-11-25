# Archive

Retired parts of Habit Arena, kept here so they can come back. Nothing here is built or tested,
and none of it touches your data. Retired on November 25, 2026.

## web: the web app's pages, run.sh, menubar.py

The Mac app writes your data since switch day (November 23, 2026), so the web pages had no job.

| Path | What it was |
|---|---|
| `web/static/` | The web app's pages (HTML, CSS, JavaScript) |
| `web/run.sh` | Started the web app on http://localhost:8080, and ran the Python tests |
| `web/menubar.py` | A Terminal quick launcher that talked to the web app |
| `web/tests/` | `test_theme.py` and its three node helpers (`*_check.mjs`): tests of the web pages' color, art and season JavaScript |

What stays in place: `core/` (the Python engine) and `server.py` (its API). Python is the answer
key: the contract, the parity tools and the Python tests check the Swift engine against it. Without
`static/`, the server answers every page with a short note; the API under `/api/` works as before.
Many Swift files name the web file they were ported from (for example `static/js/art.js`): those
files are now under `archive/web/static/`.

Run the Python tests now with: `python3 -m unittest discover tests` (from the repo root).

To bring the web app back (docs/RECOVERY.md, case 7):

```bash
cd ~/Developer/habit-arena
git mv archive/web/static static
git mv archive/web/run.sh run.sh
git mv archive/web/menubar.py menubar.py
git mv archive/web/tests/* tests/
```

## iphone-lite: the Xcode iPhone app

With a free Apple ID it had to be installed again from Xcode every 7 days. The phone now runs
Habit Arena in Scriptable (free, nothing to reinstall): `docs/PHONE.md`, `./build.sh phone`.

| Path | What it was |
|---|---|
| `iphone-lite/HabitArenaLite/` | The SwiftUI app: Today, Match, Log |
| `iphone-lite/HabitArenaLiteWidgets/` | Its Lock Screen widgets and Live Activity |
| `iphone-lite/Shared/` | The Live Activity's data, shared by the two |
| `iphone-lite/IPHONE.md` | How it worked and how to install it |
| `iphone-lite/project-targets.yml` | Its two targets from `apple/project.yml` |

What stays in place: the engine's sync code (`DeviceSync`, `EventLines` in ArenaCore) and its
two-device tests, because the phone scripts write the same `iphone.jsonl` the same way. Its words
stay in `locales/en.json` (the `lite` section), so it can come back as it was.

To bring it back: move the three folders back into `apple/`, paste `project-targets.yml` under
`targets:` in `apple/project.yml`, and restore the `ios` modes of `apple/build.sh` from git history
(`git log -- apple/build.sh`, the commit before "Retire").

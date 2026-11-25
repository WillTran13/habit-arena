#!/bin/bash
# Build, test and check the Swift app. One command for every Swift session.
#   ./build.sh check    show the toolchain
#   ./build.sh test     build the engine and run its tests (HabitArenaKit)
#   ./build.sh sim      only the simulations of the planning algorithms (SimulationTests.swift)
#   ./build.sh parity   compare the Swift engine with Python on every contract case
#                       (and on build-output/real-events when it exists)
#   ./build.sh commands run every command script through both engines (apple/tools/scripts)
#   ./build.sh fuzz     random command scripts through both engines (apple/tools/fuzz.py)
#   ./build.sh verify   test + parity + commands, one report
#   ./build.sh events   copy your event log, read-only, into build-output/real-events
#   ./build.sh shadow   one day of the 7-day shadow run: events + parity, a dated line in
#                       build-output/shadow-log.txt, and the days in a row that passed
#   ./build.sh gen      generate HabitArena.xcodeproj with XcodeGen
#   ./build.sh app      build HabitArena.app into build-output/
#   ./build.sh shots    build, then render every page to PNG in build-output/shots/
#   ./build.sh breakshots  build, then only the break scenes to PNG in build-output/breakshots/
#   ./build.sh lookshots   build, then each campaign season's look (two window shots per season,
#                          demo data, one run per season) in build-output/.season-check/
#   ./build.sh breakframes build, then 6 seconds of each break scene as frames in build-output/breakframes/
#   ./build.sh all      test + parity + app + shots
#   ./build.sh run      build and open the app
#   ./build.sh demo     build and open a second copy on the demo data (the dev folder)
#   ./build.sh selftest a demo copy that checks typing, shortcuts and full screen (SelfTest.swift)
#   ./build.sh preflight  the last check before the Mac app writes your data (read-only)
#   ./build.sh release  build the app in Release into build-output/Release
#   ./build.sh install  release, then put it in /Applications and open it
#   ./build.sh sounds   every take of every sound as WAV + measurements in build-output/sounds/
#   ./build.sh ambience the break sounds as WAV + measurements in build-output/ambience/
#   ./build.sh phone    the phone scripts (phone/scriptable) into Scriptable's iCloud folder,
#                       with HA Config.json; then they show up in Scriptable on the iPhone
set -uo pipefail
export NO_COLOR=1 TERM=dumb
cd "$(dirname "$0")"
APPLE="$(pwd)"
ROOT="$(cd .. && pwd)"
OUT="$APPLE/build-output"
mkdir -p "$OUT"
mode="${1:-all}"
# The build helper passes one fixed word; a newer job name can come from build-output/task.
if [ "$mode" = check ] && [ -f "$OUT/task" ]; then
  mode="$(head -c 40 "$OUT/task" | tr -cd 'a-z-')"; rm -f "$OUT/task"
fi
if [ -x /opt/homebrew/bin/python3 ]; then PY=/opt/homebrew/bin/python3; else PY=python3; fi
echo "== mode $mode  ($(date '+%H:%M:%S'))"
exec > >(sed -u 's/\x1b\[[0-9;]*m//g; s/\x1b\]8;;[^\x1b]*\x1b\\//g') 2>&1

BIN="$APPLE/HabitArenaKit/.build/release/arena"
release_arena() {
  # The release build of the command-line engine, for the parity tools.
  (cd HabitArenaKit && swift build -c release --product arena 2>&1 | grep -E "error:|warning: var|warning: imm|Build complete" | head -120)
  [ -x "$BIN" ] || { echo "no arena binary"; return 1; }
}
run_tests() {
  (cd HabitArenaKit && swift build 2>&1 | grep -E "error:|warning:|Build complete" | head -150)
  (cd HabitArenaKit && swift test 2>&1 | grep -E "error:|failed|passed|Executed|Test Suite .* (passed|failed)|^SIM " | tail -140)
}

case "$mode" in
  check)
    swift --version; xcrun --show-sdk-version; xcodebuild -version; command -v xcodegen && xcodegen --version; $PY --version
    # The Metal toolchain (a separate download since Xcode 26): compile one small shader.
    xcodebuild -showComponent MetalToolchain 2>&1 | head -4
    printf '#include <metal_stdlib>\nusing namespace metal;\nkernel void k(device float *a [[buffer(0)]]) { a[0] = 1; }\n' > "$OUT/metal-check.metal"
    xcrun metal -c "$OUT/metal-check.metal" -o "$OUT/metal-check.air" && echo "Metal: a shader compiles"
    ;;
  sounds)
    # Every take of every sound as WAV, with its measurements (docs/SOUND.md).
    rm -rf "$OUT/sounds"; mkdir -p "$OUT/sounds"
    (cd HabitArenaKit && swift build -c release --product arena-sounds 2>&1 | grep -E "error:|warning:|Compiling|Build complete" | grep -v Compiling | head -40)
    HabitArenaKit/.build/release/arena-sounds "$OUT/sounds" | tail -100
    ;;
  ios-kit)
    # The engine and the sounds built for the iPhone simulator (the phone app shares them).
    for scheme in ArenaCore ArenaSound; do
      (cd HabitArenaKit && xcodebuild -scheme "$scheme" -destination 'generic/platform=iOS Simulator' \
        -derivedDataPath "$OUT/DerivedData-ios" build 2>&1 | grep -E "error:|BUILD (SUCCEEDED|FAILED)|\*\* " | head -60)
    done
    ;;
  demo-state)
    # The demo case's state and summary as JSON (what the iPhone app reads), for building it.
    release_arena || exit 1
    "$BIN" dump --events "$ROOT/contract/cases/demo-three-months/events" --repo "$ROOT" --now 2026-11-20T18:00:00Z --tz America/Los_Angeles > "$OUT/demo-dump.json" 2>&1
    head -c 400 "$OUT/demo-dump.json"; echo; wc -c "$OUT/demo-dump.json"
    ;;
  ios|ios-shots)
    # The iPhone Lite app for the simulator; ios-shots also runs it on the demo data and takes
    # screenshots into build-output/ios-shots/ (no signing needed for the simulator).
    $PY "$APPLE/tools/keycheck.py" || exit 1
    xcodegen generate --spec project.yml --project . 2>&1 | tail -1
    rm -rf "$OUT/DerivedData-ios/Build/Products/Debug-iphonesimulator/HabitArenaLite.app"
    xcodebuild -project HabitArena.xcodeproj -scheme HabitArenaLite -configuration Debug -destination 'generic/platform=iOS Simulator' \
      -derivedDataPath "$OUT/DerivedData-ios" CODE_SIGNING_ALLOWED=NO build > "$OUT/xcodebuild-ios.log" 2>&1
    grep -E "error:|warning: .*HabitArenaLite|BUILD (SUCCEEDED|FAILED)" "$OUT/xcodebuild-ios.log" | grep -v appintents | head -80
    grep -q "BUILD SUCCEEDED" "$OUT/xcodebuild-ios.log" || { echo "== ios build failed"; exit 1; }
    if [ "$mode" = ios-shots ]; then
      APPL="$OUT/DerivedData-ios/Build/Products/Debug-iphonesimulator/HabitArenaLite.app"
      DEV="$(xcrun simctl list devices available | grep -m1 -E "iPhone 17 \(" | grep -oE "[0-9A-F-]{36}")"
      [ -n "$DEV" ] || { echo "no iPhone 17 simulator"; exit 1; }
      xcrun simctl boot "$DEV" 2>/dev/null; xcrun simctl bootstatus "$DEV" -b > /dev/null
      xcrun simctl status_bar "$DEV" override --time 9:41 --batteryState charged --batteryLevel 100 2>/dev/null
      xcrun simctl uninstall "$DEV" com.willtran.habitarenalite 2>/dev/null
      xcrun simctl install "$DEV" "$APPL"
      rm -rf "$OUT/ios-shots"; mkdir -p "$OUT/ios-shots"
      for shot in "today|--tab today" "match|--tab match" "log|--tab log" "running|--tab match --start-match" "setup|--setup" "dark|--tab today --dark"; do
        name="${shot%%|*}"; args="${shot#*|}"
        if [ "$name" = dark ]; then xcrun simctl ui "$DEV" appearance dark; args="--tab today"; else xcrun simctl ui "$DEV" appearance light; fi
        xcrun simctl terminate "$DEV" com.willtran.habitarenalite 2>/dev/null
        xcrun simctl launch "$DEV" com.willtran.habitarenalite --demo --shots --now 2026-11-20T18:00:00Z $args > /dev/null
        sleep 6
        xcrun simctl io "$DEV" screenshot "$OUT/ios-shots/$name.png" > /dev/null 2>&1 && echo "shot $name"
      done
      xcrun simctl ui "$DEV" appearance light
      xcrun simctl terminate "$DEV" com.willtran.habitarenalite 2>/dev/null
      xcrun simctl shutdown "$DEV" 2>/dev/null
    fi
    ;;
  ios-check)
    # What the iPhone build needs: the iOS SDK and a simulator runtime (read-only look).
    xcodebuild -version; xcodebuild -showsdks 2>&1 | grep -iE "ios|simulator"
    xcrun simctl list runtimes 2>&1 | head -20; xcrun simctl list devices available 2>&1 | grep -iE "iphone" | head -12
    xcodebuild -showComponent iOS 2>&1 | head -8
    ;;
  test)
    run_tests
    ;;
  soundtest)
    # Only the sound tests (ArenaSoundTests: the cues, the break themes and their sounds;
    # ArenaVoicesTests: AudioKit's instruments rendered offline).
    (cd HabitArenaKit && swift test --filter "ArenaSoundTests|AmbienceTests|ArenaVoicesTests" 2>&1 | grep -E "error:|warning:|failed|passed|Executed" | grep -v "/.build/checkouts/" | tail -80)
    ;;
  ambience)
    # The break sounds (docs/BREAK_THEMES.md): each theme's first seconds (build-output/ambience-seconds,
    # default 60) as WAV in build-output/ambience/, measured whole, music only and nature only.
    # With build-output/ambience-long present, also 20 minutes of each, measured minute by minute.
    rm -rf "$OUT/ambience"; mkdir -p "$OUT/ambience"
    (cd HabitArenaKit && swift build -c release --product arena-sounds 2>&1 | grep -E "error:|warning:|Build complete" | head -80)
    secs="$(head -c 10 "$OUT/ambience-seconds" 2>/dev/null | tr -cd '0-9.')"; [ -n "$secs" ] || secs=60
    extra=""; [ -f "$OUT/ambience-long" ] && extra="--long"
    HabitArenaKit/.build/release/arena-sounds "$OUT/ambience" --ambience "$secs" $extra | tail -60
    ;;
  sim)
    # Only the simulations of the planning algorithms (Tests/ArenaCoreTests/SimulationTests.swift).
    (cd HabitArenaKit && swift test --filter "SimulationTests|MalformedLinesTests" 2>&1 | grep -E "error:|failed|passed|Executed|^SIM " | tail -80)
    ;;
  commands)
    release_arena || exit 1
    $PY "$APPLE/tools/commands.py" --arena "$BIN" --out "$OUT/commands" "${@:2}"
    ;;
  fuzz)
    # Random command scripts. build-output/fuzz-count and fuzz-seed (numbers) pick which ones;
    # the default runs seeds 1 to 12.
    release_arena || exit 1
    COUNT="$(cat "$OUT/fuzz-count" 2>/dev/null | tr -cd '0-9')"; SEED="$(cat "$OUT/fuzz-seed" 2>/dev/null | tr -cd '0-9')"
    $PY "$APPLE/tools/commands.py" --arena "$BIN" --out "$OUT/fuzz" --fuzz "${COUNT:-12}" --seed "${SEED:-1}"
    ;;
  verify)
    run_tests
    release_arena || exit 1
    echo "== parity"
    $PY "$APPLE/tools/parity.py" --arena "$BIN" --out "$OUT/parity"
    echo "== commands"
    $PY "$APPLE/tools/commands.py" --arena "$BIN" --out "$OUT/commands"
    ;;
  events)
    # Read-only copy of the real event log, for parity on real data. Never writes the source.
    SRC="$($PY -c 'import sys; sys.path.insert(0, "'"$ROOT"'"); from core.paths import location; print(location("events"))')"
    echo "== source: $SRC"
    rm -rf "$OUT/real-events"; mkdir -p "$OUT/real-events"
    cp "$SRC"/*.jsonl "$OUT/real-events/" && ls -la "$OUT/real-events"
    date -u +%Y-%m-%dT%H:%M:%SZ > "$OUT/real-events/NOW"
    ;;
  preflight)
    # The last check before the Mac app writes your data (apple/tools/preflight.py). Read-only.
    release_arena > "$OUT/preflight-arena.txt" 2>&1
    [ -x "$BIN" ] || { tail -40 "$OUT/preflight-arena.txt"; echo "PREFLIGHT FAILED: the engine did not build"; exit 1; }
    $PY "$APPLE/tools/preflight.py" --arena "$BIN"
    ;;
  release|install)
    # The app in Release (optimized) for daily use. Building never touches your data.
    $PY "$APPLE/tools/keycheck.py" || exit 1
    command -v xcodegen >/dev/null && xcodegen generate --spec project.yml --project . 2>&1 | tail -3
    rm -rf "$OUT/Release"
    xcodebuild -project HabitArena.xcodeproj -scheme HabitArena -configuration Release \
      -derivedDataPath "$OUT/DerivedData-Release" -destination 'platform=macOS' build > "$OUT/xcodebuild-release.log" 2>&1
    grep -E "error:|BUILD (SUCCEEDED|FAILED)" "$OUT/xcodebuild-release.log" | grep -v "appintents" | head -80
    if ! grep -q "BUILD SUCCEEDED" "$OUT/xcodebuild-release.log"; then echo "== release build failed: nothing installed"; exit 1; fi
    mkdir -p "$OUT/Release"
    ditto "$OUT/DerivedData-Release/Build/Products/Release/HabitArena.app" "$OUT/Release/HabitArena.app"
    echo "== app: $OUT/Release/HabitArena.app"
    if [ "$mode" = install ]; then
      DEST=/Applications; [ -w "$DEST" ] || DEST="$HOME/Applications"; mkdir -p "$DEST"
      # A copy that is still open (from build-output or an older install) quits first;
      # otherwise macOS brings that one forward instead of opening the new one.
      if pgrep -x HabitArena >/dev/null; then
        osascript -e 'tell application id "com.habitarena.app" to quit' >/dev/null 2>&1
        for _ in $(seq 1 20); do pgrep -x HabitArena >/dev/null || break; sleep 0.5; done
        pkill -x HabitArena 2>/dev/null || true
        # Until it has really gone: macOS will not open the new copy while the old one closes.
        for _ in $(seq 1 20); do pgrep -x HabitArena >/dev/null || break; sleep 0.5; done
        sleep 1
      fi
      rm -rf "$DEST/HabitArena.app"
      ditto "$OUT/Release/HabitArena.app" "$DEST/HabitArena.app"
      # Tell Launch Services about the new copy now, not at its next scan.
      LSREG=/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister
      [ -x "$LSREG" ] && "$LSREG" -f "$DEST/HabitArena.app" >/dev/null 2>&1
      echo "== installed: $DEST/HabitArena.app"
      # Open it. Just after the old copy quits, macOS can still count it as open and answer
      # error -600 (no such process): wait a moment and try again.
      marker=$(mktemp)
      opened=no
      for _ in 1 2 3 4 5; do
        if open "$DEST/HabitArena.app" 2>/dev/null; then opened=yes; break; fi
        sleep 1
      done
      # Still running a few seconds later: it started well. Gone: it stopped at launch.
      sleep 4
      if pgrep -x HabitArena >/dev/null; then
        echo "== running"
        rm -f "$marker"
      else
        if [ "$opened" = yes ]; then echo "== it opened, then stopped"; else echo "== macOS would not open it"; fi
        crash=$(find "$HOME/Library/Logs/DiagnosticReports" -name 'HabitArena*' -newer "$marker" 2>/dev/null | head -1)
        rm -f "$marker"
        if [ -n "$crash" ]; then
          echo "== crash report: $crash"
          grep -o 'Terminating app due to[^"]*' "$crash" | head -1
          grep -o '"type" *: *"[^"]*"' "$crash" | head -1
        fi
        echo "== to try again: open $DEST/HabitArena.app"
        exit 1
      fi
    fi
    ;;
  releaseshots)
    # The Release app starts and draws every page and moment (demo data in a throwaway folder).
    APP="$OUT/Release/HabitArena.app/Contents/MacOS/HabitArena"
    [ -x "$APP" ] || { echo "== no Release app: ./build.sh release first"; exit 1; }
    rm -rf "$OUT/release-shots"; mkdir -p "$OUT/release-shots"
    "$APP" -ApplePersistenceIgnoreState YES --snapshots "$OUT/release-shots" --repo "$ROOT" > "$OUT/release-shots-run.txt" 2>&1 &
    pid=$!
    for _ in $(seq 1 400); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
    if kill -0 "$pid" 2>/dev/null; then echo "== release shots: still running after 400 s, stopped"; kill -9 "$pid"; fi
    wait "$pid" 2>/dev/null; code=$?
    n=$(ls "$OUT/release-shots" | grep -c '\.png$')
    echo "== release shots exit $code, $n pictures"
    [ "$code" = 0 ] && [ "$n" -gt 40 ]
    ;;
  shadow)
    # One day of the 7-day shadow run (TESTPLAN.md part 2). Copies the real log read-only,
    # compares both engines, and keeps a dated log. Never writes your data.
    /bin/bash "$APPLE/build.sh" events > "$OUT/shadow-events.txt" 2>&1
    /bin/bash "$APPLE/build.sh" parity > "$OUT/shadow-parity.txt" 2>&1
    tail -15 "$OUT/shadow-parity.txt"
    if grep -q "PARITY PASSED" "$OUT/shadow-parity.txt"; then result=PASSED; else result=FAILED; fi
    events=$(cat "$OUT"/real-events/*.jsonl 2>/dev/null | grep -c '"event_id"')
    # The app's day starts at 04:00: a run at 01:00 belongs to the day before.
    echo "$(date -v-4H '+%Y-%m-%d') $(date '+%a %H:%M') $result events=$events" >> "$OUT/shadow-log.txt"
    $PY - "$OUT/shadow-log.txt" <<'EOF'
import sys, datetime as dt
days = {}
for line in open(sys.argv[1]):
    p = line.split()
    if len(p) >= 4:
        day, weekday, clock, result = p[0], p[1], p[2], p[3]
        ok = result == "PASSED"
        prev = days.get(day, (True, False))
        monday = weekday == "Mon" and clock >= "04:00"
        # a day passes only if every run that day passed
        days[day] = (prev[0] and ok, prev[1] or (monday and ok))
run, monday = 0, False
d = max(dt.date.fromisoformat(k) for k in days) if days else None
while d and d.isoformat() in days and days[d.isoformat()][0]:
    run += 1
    monday = monday or days[d.isoformat()][1]
    d -= dt.timedelta(days=1)
print(f"== shadow run: {run} day(s) in a row passed; a Monday after 04:00 among them: {'yes' if monday else 'no'}")
print("== ready to switch (TESTPLAN part 4)" if run >= 7 and monday else "== not ready yet: 7 days in a row, one of them a Monday after 04:00")
EOF
    [ "$result" = PASSED ]
    ;;
  parity)
    release_arena || exit 1
    $PY "$APPLE/tools/parity.py" --arena "$BIN" --out "$OUT/parity" "${@:2}"
    ;;
  gen)
    command -v xcodegen >/dev/null || { echo "XcodeGen is missing: brew install xcodegen"; exit 1; }
    xcodegen generate --spec project.yml --project . 2>&1 | tail -20
    ;;
  app|shots|breakshots|breakframes|lookshots|run|all|uitest|perf|demo|selftest)
    if [ "$mode" = all ]; then
      (cd HabitArenaKit && swift test 2>&1 | grep -E "error:|failed|Executed" | tail -40)
    fi
    $PY "$APPLE/tools/keycheck.py" || exit 1
    command -v xcodegen >/dev/null && xcodegen generate --spec project.yml --project . 2>&1 | tail -3
    # A failed build must never leave an older app behind to run.
    rm -rf "$OUT/HabitArena.app" "$OUT/DerivedData/Build/Products/Debug/HabitArena.app"
    xcodebuild -project HabitArena.xcodeproj -scheme HabitArena -configuration Debug \
      -derivedDataPath "$OUT/DerivedData" -destination 'platform=macOS' build > "$OUT/xcodebuild.log" 2>&1
    grep -E "error:|warning: |BUILD (SUCCEEDED|FAILED)|\*\* " "$OUT/xcodebuild.log" | grep -v "appintents" | head -200
    if ! grep -q "BUILD SUCCEEDED" "$OUT/xcodebuild.log"; then echo "== build failed: nothing to run"; exit 1; fi
    APP="$(find "$OUT/DerivedData/Build/Products/Debug" -maxdepth 1 -name 'HabitArena.app' | head -1)"
    [ -n "$APP" ] && cp -R "$APP" "$OUT/HabitArena.app" && echo "== app: $OUT/HabitArena.app"
    if [ "$mode" = shots ] || [ "$mode" = all ] || [ "$mode" = breakshots ] || [ "$mode" = breakframes ]; then
      dir="$OUT/shots"; only=""
      # breakshots: only the ten break scenes, each at three moments (build-output/breakshots/).
      if [ "$mode" = breakshots ]; then dir="$OUT/breakshots"; only="--only break"; fi
      if [ "$mode" = breakframes ]; then dir="$OUT/breakframes"; only="--only breakframes"; fi
      rm -rf "$dir"; mkdir -p "$dir"
      # The app stops itself (a watchdog); this is the second guard, so the helper never waits forever.
      "$OUT/HabitArena.app/Contents/MacOS/HabitArena" -ApplePersistenceIgnoreState YES --snapshots "$dir" --repo "$ROOT" $only > "$OUT/shots-run.txt" 2>&1 &
      pid=$!
      for _ in $(seq 1 400); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
      if kill -0 "$pid" 2>/dev/null; then echo "== shots: still running after 400 s, stopped"; kill -9 "$pid"; fi
      wait "$pid" 2>/dev/null; echo "== shots exit $?"
      tail -60 "$OUT/shots-run.txt"
      ls "$dir" | head -80
    fi
    # lookshots: each campaign season's look, one run per season with its own clock (a day in
    # the middle of the season). Demo data in a throwaway folder, like every shots run.
    if [ "$mode" = lookshots ]; then
      base="$OUT/.season-check"; mkdir -p "$base"
      # Some seasons only: their dates in build-output/look-dates (empty: all thirty).
      dates="${LOOK_DATES:-}"
      [ -z "$dates" ] && [ -s "$OUT/look-dates" ] && dates="$(cat "$OUT/look-dates")"
      if [ -z "$dates" ]; then
        for y in 2027 2028 2029 2030 2031 2032 2033 2034 2035 2036; do dates="$dates $y-02-15 $y-06-15 $y-10-15"; done
      fi
      for d in $dates; do
        dir="$base/$d"; rm -rf "$dir"; mkdir -p "$dir"
        # build-output/look-full (not empty): every page, sheet and moment, not only the two pages.
        only="--only looks"; [ -s "$OUT/look-full" ] && only=""
        "$OUT/HabitArena.app/Contents/MacOS/HabitArena" -ApplePersistenceIgnoreState YES --snapshots "$dir" --repo "$ROOT" $only --now "${d}T20:00:00Z" > "$dir/run.txt" 2>&1 &
        pid=$!
        for _ in $(seq 1 150); do kill -0 "$pid" 2>/dev/null || break; sleep 1; done
        if kill -0 "$pid" 2>/dev/null; then echo "== $d: still running after 150 s, stopped"; kill -9 "$pid"; fi
        wait "$pid" 2>/dev/null
        echo "== $d: $(grep -h "look\|FAILED\|refused\|done:" "$dir/shots.txt" 2>/dev/null | sed 's/^ *[0-9.]* *//' | tr '\n' ' ')"
      done
    fi
    if [ "$mode" = run ]; then open "$OUT/HabitArena.app"; fi
    # demo: a second copy of the app on the demo data in the dev folder, never your data
    if [ "$mode" = demo ]; then open -n "$OUT/HabitArena.app" --args --demo --repo "$ROOT"; fi
    # selftest: the same, running SelfTest.swift (typing, shortcuts, full screen); results in selftest/
    # build-output/selftest-now (a date, not empty): the self-test runs on a fresh demo copy in a
    # throwaway folder with that day's clock, to see a campaign season's look in the real window.
    if [ "$mode" = selftest ]; then
      mkdir -p "$OUT/selftest"
      if [ -s "$OUT/selftest-now" ]; then
        box="${TMPDIR:-/tmp}/HabitArena-SelfTest-Season"; rm -rf "$box"; mkdir -p "$box"
        open -n "$OUT/HabitArena.app" --args -ApplePersistenceIgnoreState YES --sandbox "$box" --now "$(cat "$OUT/selftest-now")T20:00:00Z" --repo "$ROOT" --selftest "$OUT/selftest"
      else
        open -n "$OUT/HabitArena.app" --args -ApplePersistenceIgnoreState YES --demo --repo "$ROOT" --selftest "$OUT/selftest"
      fi
    fi
    ;;
  phone)
    # The Scriptable phone scripts (phone/, docs/PHONE.md): copied into Scriptable's iCloud folder,
    # with HA Config.json (numbers from config/rules.json, words from locales/en.json). iCloud then
    # brings them to Scriptable on the iPhone. Nothing here touches your data.
    DEST="$HOME/Library/Mobile Documents/iCloud~dk~simonbs~Scriptable/Documents"
    if [ ! -d "$DEST" ]; then
      echo "== Scriptable's iCloud folder is not on this Mac yet:"
      echo "   $DEST"
      echo "== On the iPhone: open Scriptable once (with iCloud Drive on), wait a minute, run this again."
      exit 1
    fi
    $PY "$ROOT/phone/make_config.py" > "$OUT/HA Config.json" || exit 1
    cp "$ROOT/phone/scriptable/"*.js "$DEST/" && cp "$OUT/HA Config.json" "$DEST/HA Config.json" || exit 1
    echo "== copied to $DEST:"
    ls -la "$DEST" | grep -E "Habit Arena|HA "
    ;;
  seenrepair)
    # A season self-test run on November 25, 2026 showed 2027-S1's opening in a sandbox and, as the
    # test copies shared your app's settings then, marked it seen for your app too (Seen.prefix
    # keeps them apart since). This puts back what was there: nothing, as no season had begun.
    dom="com.habitarena.app"
    v="$(defaults read "$dom" ha.seen.reveal 2>/dev/null)"
    echo "== ha.seen.reveal: ${v:-(none)}"
    if [ "$v" = "2027-S1" ]; then defaults delete "$dom" ha.seen.reveal && echo "== removed: the 2027-S1 opening will play on its day"; fi
    echo "== now: $(defaults read "$dom" ha.seen.reveal 2>/dev/null || echo '(none)')"
    echo "== ha.seen.epilogue: $(defaults read "$dom" ha.seen.epilogue 2>/dev/null || echo '(none)')"
    echo "== ha.seen.chapters: $(defaults read "$dom" ha.seen.chapters 2>/dev/null | tr -d '\n ' || echo '(none)')"
    ;;
  cpusample)
    # How busy the demo copy is while it sits open on Today: its CPU, then 5 seconds of samples
    # (build-output/cpu-sample.txt), the heaviest functions first. Demo data only. Run after app.
    APP="$OUT/HabitArena.app"
    [ -d "$APP" ] || { echo "no app: run ./build.sh app first"; exit 1; }
    open -n "$APP" --args -ApplePersistenceIgnoreState YES --demo --repo "$ROOT"
    sleep 15
    pid="$(pgrep -n -f "HabitArena.app/Contents/MacOS/HabitArena")"
    [ -n "$pid" ] || { echo "the app did not start"; exit 1; }
    for _ in 1 2 3; do echo "== cpu $(ps -o %cpu= -p "$pid")%"; sleep 2; done
    sample "$pid" 5 -file "$OUT/cpu-sample.txt" > /dev/null 2>&1
    echo "== cpu after sampling $(ps -o %cpu= -p "$pid")%"
    kill "$pid" 2>/dev/null
    sed -n '/Sort by top of stack/,$p' "$OUT/cpu-sample.txt" | head -45
    ;;
  clean)
    rm -rf HabitArenaKit/.build "$OUT/DerivedData"; echo cleaned
    ;;
  *)
    echo "unknown mode $mode"; exit 1
    ;;
esac

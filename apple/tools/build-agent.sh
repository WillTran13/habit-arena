#!/bin/bash
# Habit Arena build helper: lets a Claude session build and test the Swift app on
# this Mac while you are away. It waits for a request file in apple/build-output/,
# runs apple/build.sh with that one mode, and saves the log next to it.
# It only ever runs apple/build.sh from this repo, with one word from the list below.
# Stop it any time with Ctrl-C.
# It keeps the Mac awake while it runs (keep the lid open and the charger in).
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="$ROOT/apple/build-output"
mkdir -p "$OUT"
echo "Habit Arena build helper"
echo "  repo:  $ROOT"
{ echo "== sw_vers"; sw_vers; echo "== swift"; swift --version; echo "== sdk"; xcrun --show-sdk-version; xcrun --show-sdk-path;
  echo "== xcode-select"; xcode-select -p; echo "== arch"; uname -m; echo "== date"; date; } > "$OUT/machine.txt" 2>&1
sed 's/^/  /' "$OUT/machine.txt"
caffeinate -imsu -w $$ &
echo "Waiting for build requests (Ctrl-C to stop)."
while true; do
  for req in "$OUT"/request-*; do
    [ -e "$req" ] || continue
    id="${req##*/request-}"
    mode="$(head -c 40 "$req" | tr -cd 'a-z-')"
    case "$mode" in check|gen|test|app|shots|all|run|clean|events|parity|uitest|perf) ;; *) mode="check" ;; esac
    mv "$req" "$OUT/running-$id"
    echo "$(date '+%H:%M:%S')  build $id ($mode)"
    start=$(date +%s)
    ( cd "$ROOT/apple" && /bin/bash ./build.sh "$mode" ) > "$OUT/log-$id.txt" 2>&1
    code=$?
    echo "== exit $code after $(( $(date +%s) - start ))s" >> "$OUT/log-$id.txt"
    mv "$OUT/running-$id" "$OUT/done-$id"
    echo "$(date '+%H:%M:%S')  done  $id (exit $code)"
  done
  sleep 4
done

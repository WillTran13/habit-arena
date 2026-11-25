#!/usr/bin/env bash
# Habit Arena: start the app.
#   ./run.sh          start on http://localhost:8080 (this Mac only)
#   ./run.sh test     run the automated tests
#   ./run.sh --lan    also allow other devices on your Wi-Fi to open it
set -e
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
cd "$DIR"

if command -v /opt/homebrew/bin/python3 &> /dev/null; then
    PY="/opt/homebrew/bin/python3"
elif command -v python3 &> /dev/null; then
    PY="python3"
else
    echo "Python 3 is required to run Habit Arena."
    exit 1
fi

if [ "$1" = "test" ]; then
    exec $PY -m unittest discover tests
fi

PORT=8080
echo "Habit Arena: http://localhost:$PORT  (Ctrl+C to stop)"
if command -v open &> /dev/null; then
    (sleep 1 && open "http://localhost:$PORT") &
fi
exec $PY server.py "$PORT" "$@"

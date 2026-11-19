#!/usr/bin/env bash
# Habit Arena - Quick Launch Script

set -e
DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
cd "$DIR"

# Choose python3 binary
if command -v /opt/homebrew/bin/python3 &> /dev/null; then
    PY="/opt/homebrew/bin/python3"
elif command -v python3 &> /dev/null; then
    PY="python3"
else
    echo "Python 3 is required to run Habit Arena."
    exit 1
fi

echo "=========================================================="
echo "          HABIT ARENA — Personal Habit Tracker"
echo "=========================================================="
echo "Running tests to verify scoring, streaks, and rules..."
$PY -m unittest discover tests

PORT=8080

echo ""
echo "Starting Habit Arena server on port $PORT..."
echo "Open in your browser: http://localhost:$PORT"
echo "Press Ctrl+C to stop."
echo ""

# Attempt to open browser automatically on macOS
if command -v open &> /dev/null; then
    (sleep 1 && open "http://localhost:$PORT") &
fi

exec $PY server.py "$PORT"

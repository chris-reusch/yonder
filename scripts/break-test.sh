#!/bin/sh
# Runs the whole break cycle with a debug copy: a 4-second break every 3
# seconds of screen time. Its covers sit under every window and make no
# sound (YONDER_DEV_BEHIND), so it gets in nobody's way; what happened is
# read from its log. The screen must be unlocked with the displays on.
#   scripts/break-test.sh [picture.png]
# With a path, it also saves a picture of a cover, drawn over a made-up
# backdrop instead of the real screen (YONDER_DEV_SAMPLE).
set -eu
cd "$(dirname "$0")/.."

YONDER_BUILD_CONFIG=debug YONDER_SIGN_IDENTITY=- scripts/bundle.sh >/dev/null 2>&1
DIR=$(mktemp -d)
SAMPLE=${1:+1}
env YONDER_DEV_EVERY=3 YONDER_DEV_BREAK=4 YONDER_DEV_AWAY=100000 YONDER_DEV_BEHIND=1 \
    ${SAMPLE:+YONDER_DEV_SAMPLE=1} build/Yonder.app/Contents/MacOS/Yonder 2>"$DIR/log" &
PID=$!
trap 'kill $PID 2>/dev/null || true; rm -rf "$DIR"' EXIT

if [ -n "${1:-}" ]; then
    # Halfway through the first break: the cover has faded in.
    sleep 5
    ID=$(sed -n 's/^yonder: cover: window \([0-9]*\).*/\1/p' "$DIR/log" | head -1)
    if [ -n "$ID" ]; then
        screencapture -x -o -l "$ID" "$1" && echo "saved  $1"
    else
        echo "no cover to take a picture of" >&2
    fi
    sleep 8
else
    sleep 13
fi

FAILED=0
# expect <what> <at least> <log line>
expect() {
    n=$(grep -c -x -F "$3" "$DIR/log" || true)
    if [ "$n" -ge "$2" ]; then
        echo "ok    $1"
    else
        echo "FAIL  $1 (\"$3\" $n times)"
        FAILED=1
    fi
}
expect "a break starts after 3 s of screen time" 1 "yonder: break: start"
expect "it ends by itself after 4 s" 1 "yonder: break: done"
expect "the next one comes 3 s later" 2 "yonder: break: start"
exit $FAILED

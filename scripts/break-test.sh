#!/bin/sh
# Runs the whole break cycle with two debug copies, one with the chime off
# and one with it on: a 4-second break every 3 seconds of screen time.
# Their covers sit under every window and make no sound (YONDER_DEV_BEHIND;
# the log says when the chime would), so they get in nobody's way; what
# happened is read from their logs. The screen must be unlocked with the
# displays on.
#   scripts/break-test.sh [picture.png]
# With a path, it also saves a picture of a cover, drawn over a made-up
# backdrop instead of the real screen (YONDER_DEV_SAMPLE).
set -eu
cd "$(dirname "$0")/.."

YONDER_BUILD_CONFIG=debug YONDER_SIGN_IDENTITY=- scripts/bundle.sh >/dev/null 2>&1
DIR=$(mktemp -d)
SAMPLE=${1:+1}
PIDS=
# run <chime>: a copy with the chime YES or NO, whatever Settings says
run() {
    env YONDER_DEV_EVERY=3 YONDER_DEV_BREAK=4 YONDER_DEV_AWAY=100000 YONDER_DEV_BEHIND=1 \
        ${SAMPLE:+YONDER_DEV_SAMPLE=1} build/Yonder.app/Contents/MacOS/Yonder -chime "$1" 2>"$DIR/$1" &
    PIDS="$PIDS $!"
}
trap '{ kill $PIDS && wait $PIDS; } 2>/dev/null || true; rm -rf "$DIR"' EXIT
run NO
run YES

if [ -n "${1:-}" ]; then
    # Halfway through the first break: the cover has faded in.
    sleep 5
    ID=$(sed -n 's/^yonder: cover: window \([0-9]*\).*/\1/p' "$DIR/NO" | head -1)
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
# expect <what> <chime> <at least> <at most> <log line>
expect() {
    n=$(grep -c -x -F "$5" "$DIR/$2" || true)
    if [ "$n" -ge "$3" ] && [ "$n" -le "$4" ]; then
        echo "ok    $1"
    else
        echo "FAIL  $1 (\"$5\" $n times)"
        FAILED=1
    fi
}
expect "a break starts after 3 s of screen time" NO 1 9 "yonder: break: start"
expect "it ends by itself after 4 s" NO 1 9 "yonder: break: done"
expect "the next one comes 3 s later" NO 2 9 "yonder: break: start"
expect "no chime when it's off" NO 0 0 "yonder: chime"
expect "a chime when it's on" YES 1 9 "yonder: chime"
exit $FAILED

#!/bin/sh
# Run inside the Ubuntu image with --network none. No account or physical audio device.
set -eu
cd "$(dirname "$0")/.."
export XDG_RUNTIME_DIR="$(mktemp -d)"
export HOME="$XDG_RUNTIME_DIR" DISPLAY=:91 QT_QPA_PLATFORM=xcb BEYOND_PROFILE_GRAPHICS=economy
unset PULSE_SERVER
Xvfb "$DISPLAY" -screen 0 420x860x24 -nolisten tcp >/dev/null 2>&1 &
display_pid=$!
trap 'kill "$display_pid" 2>/dev/null || true; pulseaudio -k 2>/dev/null || true; rm -rf "$XDG_RUNTIME_DIR"' EXIT
pulseaudio --start --exit-idle-time=-1
pactl load-module module-null-sink sink_name=check
pactl set-default-sink check
ffmpeg -loglevel error -f lavfi -i testsrc2=size=360x640:rate=24 -f lavfi -i sine=frequency=410 \
    -t 2.2 -c:v libx264 -preset ultrafast -c:a aac "$XDG_RUNTIME_DIR/video0.mp4"
for i in 1 2 3; do ln "$XDG_RUNTIME_DIR/video0.mp4" "$XDG_RUNTIME_DIR/video$i.mp4"; done
dbus-run-session python3 -u tests/check_playback.py --profile

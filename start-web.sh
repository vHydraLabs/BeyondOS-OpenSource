#!/bin/sh
# Arranca BeyondOS en una pantalla virtual y la sirve por noVNC
set -eu
export DISPLAY=:1 XDG_RUNTIME_DIR=/tmp/beyondos-rt QT_QPA_PLATFORM=xcb QSG_RHI_BACKEND=opengl BEYOND_WEB=1
mkdir -p -m 700 "$XDG_RUNTIME_DIR"
pulseaudio --start --exit-idle-time=-1
Xvfb :1 -screen 0 420x860x24 -nolisten tcp &
# Espera a que Xvfb cree su socket en lugar de dormir un tiempo fijo.
for _ in $(seq 1 50); do [ -S /tmp/.X11-unix/X1 ] && break; sleep 0.2; done
x11vnc -display :1 -forever -shared -localhost -nopw -quiet &
python3 "$(dirname "$(realpath "$0")")/web_gateway.py" &
exec dbus-run-session python3 "$(dirname "$(realpath "$0")")/main.py"

#!/bin/sh
# Arranca BeyondOS en una pantalla virtual y la sirve por noVNC
set -eu
export DISPLAY=:1 XDG_RUNTIME_DIR=/tmp/beyondos-rt QT_QPA_PLATFORM=xcb QSG_RHI_BACKEND=opengl BEYOND_WEB=1
mkdir -p -m 700 "$XDG_RUNTIME_DIR"
pulseaudio --start --exit-idle-time=-1
# Xvnc (TigerVNC) acepta que el navegador cambie el tamaño de la pantalla.
rm -f /tmp/.X1-lock /tmp/.X11-unix/X1
Xvnc :1 -geometry 420x860 -depth 24 -rfbport 5900 -localhost -SecurityTypes None -AlwaysShared -nolisten tcp &
# Espera a que el servidor X cree su socket en lugar de dormir un tiempo fijo.
for _ in $(seq 1 50); do [ -S /tmp/.X11-unix/X1 ] && break; sleep 0.2; done
python3 "$(dirname "$(realpath "$0")")/web_gateway.py" &
exec dbus-run-session python3 "$(dirname "$(realpath "$0")")/main.py"

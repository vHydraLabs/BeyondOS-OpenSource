#!/bin/sh
# Captura cuadros de BeyondOS en un contenedor sin red.
#   sh tools/capture.sh docs/motion/despues            todos los escenarios
#   sh tools/capture.sh /tmp/x 03_abrir_app,04_cerrar_app   solo esos
set -eu
src=$(cd "$(dirname "$0")/.." && pwd)
mkdir -p "$1"
out=$(cd "$1" && pwd)
only=${2:-}
# En macOS el usuario del contenedor escribe en el montaje con los permisos del anfitrión.
if ! docker image inspect beyondos-capture >/dev/null 2>&1; then
  docker build -t beyondos-motion "$src"
  printf 'FROM beyondos-motion\nUSER root\nRUN apt-get update && apt-get install -y --no-install-recommends faketime && rm -rf /var/lib/apt/lists/*\nUSER beyondos\n' | docker build -t beyondos-capture -
fi
exec docker run --rm --network none -v "$src:/src:ro" -v "$out:/out" -e MOTION_ONLY="$only" \
  -e MOTION_STEP="${MOTION_STEP:-50}" -e BEYOND_PROFILE_GRAPHICS="${BEYOND_PROFILE_GRAPHICS:-balanced}" \
  -e SCREEN="${SCREEN:-420x860}" -e MOTION_SLOW="${MOTION_SLOW:-10}" beyondos-capture sh -c '
    cp -r /src /tmp/work && cd /tmp/work && sh bake.sh >/dev/null &&
    export XDG_RUNTIME_DIR=/tmp/rt QT_QPA_PLATFORM=xcb QSG_RHI_BACKEND=opengl DISPLAY=:1 BEYOND_WEB=1 &&
    mkdir -p -m 700 $XDG_RUNTIME_DIR
    Xvfb :1 -screen 0 ${SCREEN}x24 -nolisten tcp >/dev/null 2>&1 &
    sleep 1
    if [ "$MOTION_SLOW" != 1 ]; then
      export LD_PRELOAD=/usr/lib/x86_64-linux-gnu/faketime/libfaketimeMT.so.1 FAKETIME_NO_CACHE=1
      export FAKETIME="+0 x$(python3 -c "print(1/$MOTION_SLOW)")"
    fi
    MOTION_SRC=/tmp/work dbus-run-session python3 /tmp/work/tools/motion_capture.py 2>&1 | tee /out/log.txt'

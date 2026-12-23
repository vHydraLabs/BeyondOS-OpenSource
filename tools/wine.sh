#!/bin/sh
# Programas de Windows. BeyondOS solo habla Wayland y Wine usa X11: todos comparten una ventana Xwayland.
# Se instala como /usr/local/bin/wine para que también la usen los accesos que crean los instaladores.
real=/usr/bin/wine
if [ -n "${DISPLAY:-}" ] || [ -z "${WAYLAND_DISPLAY:-}" ]; then exec "$real" "$@"; fi

number=$((100 + $(id -u) % 800))
export DISPLAY=":$number"
(
    flock 9
    if [ ! -S "/tmp/.X11-unix/X$number" ]; then
        # Se cierra sola 15 s después de salir el último programa.
        Xwayland "$DISPLAY" -terminate 15 -geometry 960x600 >/dev/null 2>&1 9>&- &
        for _ in $(seq 100); do [ -S "/tmp/.X11-unix/X$number" ] && break; sleep 0.1; done
    fi
    marker="${WINEPREFIX:-$HOME/.wine}/.beyondos"
    if [ ! -f "$marker" ]; then
        # Escritorio virtual: Wine dibuja sus barras de título y las ventanas se pueden mover.
        "$real" reg add 'HKCU\Software\Wine\Explorer' /v Desktop /d Default /f >/dev/null 2>&1 9>&- &&
        "$real" reg add 'HKCU\Software\Wine\Explorer\Desktops' /v Default /d 960x600 /f >/dev/null 2>&1 9>&- &&
        # Se aplica cuando Wine vuelve a arrancar: se espera a que termine esta primera vez.
        wineserver -w 9>&- &&
        touch "$marker"
    fi
) 9>"${XDG_RUNTIME_DIR:-/tmp}/beyondos-wine-$(id -u).lock"
exec "$real" "$@"

#!/bin/bash
# Deja en la partición de arranque (visible en cualquier PC) los datos para saber por qué va lento.
out=/boot/firmware/beyondos-informe.txt
sleep 90
while true; do
  {
    date; tr -d '\0' < /proc/device-tree/model; echo
    free -h; uptime
    echo "Pantalla:"; head -n2 /sys/class/drm/card*/modes 2>/dev/null
    echo "CPU: $(cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor) $(cat /sys/class/thermal/thermal_zone0/temp)"
    ps -eLo pcpu,pid,comm --sort=-pcpu | head -25
    pid=$(systemctl show -p MainPID --value beyondos)
    echo "Drivers:"; pgrep -f main.py | while read -r p; do grep -ohE '[^/]*(_dri|llvmpipe|swrast|v3d|vc4|gallium)[^/]*\.so[^ ]*' "/proc/$p/maps"; done | sort -u
    journalctl -u beyondos -b --no-pager | grep -iE 'GL_|renderer|llvmpipe|error|warn' | head -40
    journalctl -u beyondos -b --no-pager | tail -30
  } > "$out.tmp" 2>&1
  mv "$out.tmp" "$out"; sync
  sleep 120
done

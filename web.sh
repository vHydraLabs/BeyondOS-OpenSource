#!/bin/bash
# Lanzador para la pantalla QML en un navegador local o por HTTPS.
set -euo pipefail
cd "$(dirname "$0")"
mode=local
archive=""
case "${1:-}" in
  --internet) mode=internet; shift ;;
  --help|-h)
    printf '%s\n' 'bash web.sh [takeout.zip]     Sesión local persistente' \
                  'bash web.sh --internet        Sesión temporal HTML5 protegida por clave'
    exit 0 ;;
esac
if [[ $# -gt 1 || ( "$mode" == internet && $# -gt 0 ) ]]; then
  echo "La vista remota usa una sesión temporal sin archivos del equipo." >&2
  exit 2
fi
if [[ $# -gt 0 ]]; then
  [[ -f "$1" ]] || { echo "No se encontró el ZIP de Google Fotos" >&2; exit 1; }
  archive="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
fi
image="${BEYOND_WEB_IMAGE:-beyondos-web}"
if [[ "${BEYOND_SKIP_BUILD:-0}" != 1 ]]; then docker build -t "$image" .; fi
zone="$(readlink /etc/localtime 2>/dev/null | sed 's#.*zoneinfo/##' || true)"
if [[ -z "$zone" || "$zone" == /* ]]; then zone="${TZ:-UTC}"; fi
if [[ "$mode" == internet ]]; then
  tunnel="${BEYOND_TUNNEL_IMAGE:-cloudflare/cloudflared@sha256:cfe98613e211b393c5dd7dfd7adc4d302a16d87d7601b5f193edf343cc1e0254}"
  docker image inspect "$tunnel" > /dev/null 2>&1 || docker pull "$tunnel"
  session="$(docker run -d --rm --init --shm-size=512m -e TZ="$zone" -e BEYOND_WEB_REMOTE=1 \
    --security-opt=no-new-privileges --cap-drop=ALL --pids-limit 400 "$image")"
  cleanup_web_preview() {
    if [[ -n "${bridge:-}" ]]; then docker stop -t 3 "$bridge" >/dev/null 2>&1 || true; fi
    docker stop -t 6 "$session" >/dev/null 2>&1 || true
  }
  trap cleanup_web_preview EXIT
  trap 'exit 130' INT TERM HUP
  for n in {1..60}; do
    if docker exec "$session" test -s /tmp/beyondos-rt/access-key 2>/dev/null; then break; fi
    sleep 1
  done
  docker exec "$session" test -s /tmp/beyondos-rt/access-key || { echo "No arrancó la página de BeyondOS." >&2; exit 1; }
  bridge="$(docker run -d --rm --network "container:$session" --security-opt=no-new-privileges \
     --cap-drop=ALL "$tunnel" tunnel --no-autoupdate --protocol http2 --url http://127.0.0.1:6080)"
  for n in {1..60}; do
    address="$(docker logs "$bridge" 2>&1 | grep -Eo 'https://[a-zA-Z0-9-]+\.trycloudflare\.com' | tail -1 || true)"
    if [[ -n "$address" ]]; then break; fi
    if ! docker inspect "$bridge" >/dev/null 2>&1; then break; fi
    sleep 1
  done
  [[ -n "${address:-}" ]] || { echo 'No se pudo crear el túnel temporal HTTPS.' >&2; exit 1; }
  printf '\nAbre %s en el navegador del otro dispositivo.\n' "$address"
  printf 'Clave temporal  '
  docker exec "$session" cat /tmp/beyondos-rt/access-key
  printf '%s\n' 'Todos los visitantes autorizados comparten la pantalla de prueba.' \
    'Usa datos de prueba. Ctrl+C cierra el enlace y elimina la sesión temporal.'
  docker wait "$bridge" >/dev/null
else
  port="${BEYOND_PORT:-6080}"
  volume="beyondos-home"
  if [[ -n "$(docker ps -q --filter volume=beyondos-home)" ]]; then
    if [[ -z "${BEYOND_PORT:-}" ]]; then port=16080; fi
    volume="beyondos-home-$port"
    if [[ -n "$(docker ps -q --filter volume="$volume")" ]]; then
      echo "Ya hay una vista en http://127.0.0.1:$port/"
      exit 0
    fi
    printf 'Hay otra instancia activa. Se usará un perfil independiente en %s.\n' "$volume"
  fi
  url="http://127.0.0.1:$port/"
  google_client="${BEYOND_GOOGLE_CLIENT:-$HOME/.config/BeyondOS/google-client.json}"
  extra=()
  if [[ -f "$google_client" ]]; then
    extra+=(-v "$google_client:/run/google-client.json:ro" -e BEYOND_GOOGLE_CLIENT=/run/google-client.json -p 127.0.0.1:6081:6081)
  fi
  if [[ -n "$archive" ]]; then extra+=(-v "$archive:/run/google-takeout.zip:ro"); fi
  bind=127.0.0.1
  if [[ "${BEYOND_LAN:-0}" == 1 ]]; then
    bind=0.0.0.0
    lan="$(ipconfig getifaddr en0 2>/dev/null || hostname -I 2>/dev/null | awk '{print $1}' || true)"
    [[ -n "$lan" ]] && printf 'En el celular (mismo Wi-Fi), abre http://%s:%s/\n' "$lan" "$port"
  fi
  printf 'Abre %s en este equipo. Ctrl+C cierra la vista.\n' "$url"
  if [[ "${BEYOND_OPEN:-0}" == 1 ]] && command -v xdg-open >/dev/null; then
    (for n in {1..40}; do if curl -fsS "$url" >/dev/null 2>&1; then xdg-open "$url"; break; fi; sleep 1; done) &
  fi
  exec docker run --rm --init --shm-size=512m -e TZ="$zone" -v "$volume:/home/beyondos" \
    -p "$bind:$port:6080" ${extra[@]+"${extra[@]}"} "$image"
fi

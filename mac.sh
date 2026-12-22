#!/bin/bash
# Vista QML local. El compositor y los controles del sistema siguen en Linux.
set -euo pipefail
cd "$(dirname "$0")"
export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8

cache="$HOME/Library/Caches/BeyondOS"
arch="$(uname -m)"
if [[ -z "${BEYOND_ENV:-}" && -z "${BEYOND_PYTHON:-}" && -x "$cache/mac-3.13-$arch/bin/python" ]]; then
  BEYOND_ENV="$cache/mac-3.13-$arch"
fi
if [[ -z "${BEYOND_ENV:-}" || ! -x "$BEYOND_ENV/bin/python" ]]; then
  # Finder no siempre hereda el PATH de la terminal.
  base="${BEYOND_PYTHON:-python3}"
  if [[ -z "${BEYOND_PYTHON:-}" && -x /Library/Frameworks/Python.framework/Versions/3.13/bin/python3 ]]; then
    base=/Library/Frameworks/Python.framework/Versions/3.13/bin/python3
  fi
  version="$("$base" -c 'import sys; print("%d.%d" % sys.version_info[:2])')"
  BEYOND_ENV="${BEYOND_ENV:-$cache/mac-$version-$arch}"
  if [[ ! -x "$BEYOND_ENV/bin/python" ]]; then
    "$base" -m venv "$BEYOND_ENV"
  fi
fi
python="$BEYOND_ENV/bin/python"
stamp="$(cat requirements-mac.txt requirements-whatsapp.txt requirements-media-mac.txt requirements-intelligence-mac.txt | shasum | cut -d ' ' -f1)"
if [[ ! -f "$BEYOND_ENV/.beyond-version" || "$(<"$BEYOND_ENV/.beyond-version")" != "$stamp" ]]; then
  "$python" -m pip install --prefer-binary -r requirements-mac.txt -r requirements-whatsapp.txt -r requirements-intelligence-mac.txt
  "$python" -m pip install --no-deps --upgrade --target "$BEYOND_ENV/media" -r requirements-media-mac.txt
  printf '%s\n' "$stamp" > "$BEYOND_ENV/.beyond-version"
fi
export PATH="$BEYOND_ENV/media/ffmpeg/binaries:$BEYOND_ENV/bin:$PATH"
export PYTHONPATH="$BEYOND_ENV/media${PYTHONPATH:+:$PYTHONPATH}"
export PYTHONDONTWRITEBYTECODE=1
export QT_MEDIA_BACKEND="${QT_MEDIA_BACKEND:-darwin}"
exec "$python" main.py "$@"

#!/bin/bash
# Always run the code that sits next to this file, never a cached copy.
# Resolve symlinks so a shortcut elsewhere still finds the project folder.
src="$0"; while [ -L "$src" ]; do t="$(readlink "$src")"; case "$t" in /*) src="$t";; *) src="$(dirname "$src")/$t";; esac; done
cd "$(dirname "$src")" || exit 1
find . -name __pycache__ -type d -not -path "./build/*" -prune -exec rm -rf {} + 2>/dev/null
# Compiled QML caches (Qt keeps them under the interpreter's name too) can hold stale code.
rm -rf "$HOME/Library/Caches/BeyondOS/qmlcache" "$HOME/Library/Caches/Python/qmlcache" 2>/dev/null
# Close any running BeyondOS (this folder or another) so the newest code is what you see.
for pid in $(pgrep -f "main.py" 2>/dev/null); do
  dir=$(lsof -a -p "$pid" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')
  case "$dir" in
    *aurora-os*|*BeyondOS*|*beyondos*|"$(pwd)") echo "Closing previous BeyondOS (pid $pid) from: $dir"; kill "$pid" 2>/dev/null ;;
  esac
done
sleep 1
# Qt shader / QtQuick / QML disk caches.
rm -rf "$HOME/Library/Caches/BeyondOS/qtshadercache"* "$HOME/Library/Caches/qtshadercache"* \
       "$HOME/Library/Caches/QtProject" 2>/dev/null
find . \( -name "*.qmlc" -o -name "*.jsc" \) -not -path "./build/*" -delete 2>/dev/null
export QML_DISABLE_DISK_CACHE=1 QSG_RHI_DISABLE_DISK_CACHE=1 PYTHONDONTWRITEBYTECODE=1
echo "BeyondOS · starting from: $(pwd)"
echo "AboutPhone.qml · $(stat -f '%Sm' apps/AboutPhone.qml)"
echo "LockScreen.qml · $(stat -f '%Sm' LockScreen.qml)"
exec bash mac.sh "$@"

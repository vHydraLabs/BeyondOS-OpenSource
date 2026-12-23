#!/bin/sh
# Todo lo de Windows aparte de los paquetes: .NET, acceso de escritorio y doble clic. Lo usan system.sh y el Dockerfile.
set -eu
src=$(cd "$(dirname "$0")/.." && pwd)
[ -x /usr/bin/wine ] || exit 0

# .NET (Mono) y el motor web (Gecko) que Wine pediría descargar en el primer uso.
while read -r folder url sum; do
  install -d "/usr/share/wine/$folder"
  file="/usr/share/wine/$folder/${url##*/}"
  [ -f "$file" ] || curl -fsSL "$url" -o "$file"
  echo "$sum  $file" | sha256sum -c -
done <<'L'
mono https://dl.winehq.org/wine/wine-mono/8.1.0/wine-mono-8.1.0-x86.msi 0ed3ec533aef79b2f312155931cf7b1080009ac0c5b4c2bcfeb678ac948e0810
gecko https://dl.winehq.org/wine/wine-gecko/2.47.4/wine-gecko-2.47.4-x86.msi 26cecc47706b091908f7f814bddb074c61beb8063318e9efc5a7f789857793d6
gecko https://dl.winehq.org/wine/wine-gecko/2.47.4/wine-gecko-2.47.4-x86_64.msi e590b7d988a32d6aa4cf1d8aa3aa3d33766fdd4cf4c89c2dcc2095ecb28d066f
L

install -m 755 "$src/tools/wine.sh" /usr/local/bin/wine
install -m 755 "$src/tools/exe.py" /usr/local/bin/beyondos-exe
cat > /usr/share/applications/beyondos-windows.desktop <<'S'
[Desktop Entry]
Type=Application
Name=Windows
Exec=wine explorer
Icon=wine
S
cat > /usr/share/applications/beyondos-exe.desktop <<'S'
[Desktop Entry]
Type=Application
Name=Programa de Windows
Exec=beyondos-exe %f
MimeType=application/vnd.microsoft.portable-executable;application/x-ms-dos-executable;application/x-msdownload;application/x-msi;application/x-ms-shortcut;
NoDisplay=true
S
mkdir -p /etc/xdg
{ echo '[Default Applications]'
  for type in application/vnd.microsoft.portable-executable application/x-ms-dos-executable application/x-msdownload application/x-msi application/x-ms-shortcut; do
    echo "$type=beyondos-exe.desktop"
  done; } > /etc/xdg/mimeapps.list

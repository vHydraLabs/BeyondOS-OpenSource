#!/bin/sh
# Ajustes de sistema de BeyondOS (cuentas, permisos, cursor, betas). Se puede repetir: lo usan install.sh y el actualizador.
set -eu
src=$(cd "$(dirname "$0")/.." && pwd)

groupadd -f beyondos-users
groupadd -f beyondos-admin
gpasswd -a beyondos beyondos-users >/dev/null
gpasswd -a beyondos beyondos-admin >/dev/null

install -m 755 "$src/tools/accounts.py" /usr/local/sbin/beyondos-accounts
install -m 755 "$src/tools/update.py" /usr/local/sbin/beyondos-update

cat > /etc/systemd/system/beyondos-accounts.socket <<'S'
[Unit]
Description=Cuentas de BeyondOS
[Socket]
ListenStream=/run/beyondos-accounts.sock
SocketGroup=beyondos-users
SocketMode=0660
Accept=yes
MaxConnections=8
[Install]
WantedBy=sockets.target
S
cat > /etc/systemd/system/beyondos-accounts@.service <<'S'
[Unit]
Description=Petición de cuentas de BeyondOS
[Service]
ExecStart=/usr/local/sbin/beyondos-accounts
StandardInput=socket
StandardOutput=journal
StandardError=journal
S
cat > /etc/systemd/system/beyondos-update@.service <<'S'
[Unit]
Description=Actualización beta %i de BeyondOS
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/beyondos-update %i
S

# Teclado de Firefox (ver tools/firefox-keyboard.c).
if command -v gcc >/dev/null; then
  gcc -shared -fPIC -O2 -o /usr/local/lib/beyondos-firefox.so "$src/tools/firefox-keyboard.c" -ldl -l:libwayland-client.so.0
fi

sh "$src/tools/wine-setup.sh"

# Cursor propio (el que dibuja Qt sobre la pantalla).
mkdir -p /etc/beyondos /etc/systemd/system/beyondos.service.d
cat > /etc/beyondos/cursor.json <<'S'
{"image": "/opt/beyondos/assets/cursor/atlas.png", "cursorsPerRow": 8,
 "hotSpots": [[3,2],[16,3],[16,16],[16,16],[16,16],[16,16],[16,16],[16,16],[16,16],[16,16],[16,16],[16,16],[16,16],[12,3],[16,16],[3,2],[3,2],[16,16],[16,16],[3,2],[3,2],[3,2]]}
S
printf '[Service]\nEnvironment=QT_QPA_EGLFS_CURSOR=/etc/beyondos/cursor.json\n' > /etc/systemd/system/beyondos.service.d/cursor.conf

cat > /etc/polkit-1/rules.d/50-beyondos.rules <<'R'
polkit.addRule(function(action, subject) {
  if (subject.isInGroup("beyondos-admin") && action.id == "org.freedesktop.systemd1.manage-units" &&
      action.lookup("verb") == "start" && /^beyondos-update@[0-9]+\.service$/.test(action.lookup("unit"))) return polkit.Result.YES;
  if (subject.isInGroup("beyondos-users") && (action.id.indexOf("org.freedesktop.NetworkManager.") == 0 ||
      action.id.indexOf("org.freedesktop.login1.power-off") == 0 ||
      action.id.indexOf("org.freedesktop.login1.suspend") == 0 ||
      action.id.indexOf("net.hadess.PowerProfiles") == 0 ||
      action.id.indexOf("org.freedesktop.UPower.PowerProfiles") == 0)) return polkit.Result.YES;
});
R
systemctl daemon-reload
systemctl enable beyondos-accounts.socket
[ ! -d /run/systemd/system ] || systemctl restart beyondos-accounts.socket

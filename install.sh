#!/bin/bash
# Convierte Ubuntu 24.04 (PC, VM o Raspberry Pi) en BeyondOS. Uso: sudo bash install.sh
set -euo pipefail
[ "$EUID" -eq 0 ] || { echo "Ejecuta con sudo"; exit 1; }
cd "$(dirname "$0")"
apt-get update
apt-get install -y python3-pyqt6 python3-pyqt6.qtquick qml6-module-qtquick \
  curl fonts-noto-color-emoji \
  qml6-module-qtquick-window qml6-module-qtwayland-compositor qml6-module-qtqml-workerscript \
  qt6-wayland qt6-image-formats-plugins libqt6svg6 libqt6opengl6t64 papirus-icon-theme network-manager polkitd dbus-user-session \
  adwaita-icon-theme pipewire pipewire-pulse wireplumber bluez fprintd power-profiles-daemon \
  python3-pyqt6.qtmultimedia qml6-module-qtmultimedia qt6-shader-baker libgl1-mesa-dri \
  python3-gi python3-gst-1.0 gir1.2-gst-plugins-base-1.0 libcamera-ipa gstreamer1.0-libcamera \
  gstreamer1.0-plugins-good gstreamer1.0-libav gstreamer1.0-pulseaudio ca-certificates epiphany-browser \
  python3-venv python3-pil python3-numpy python3-reportlab python3-cryptography libspa-0.2-bluetooth \
  ffmpeg tesseract-ocr tesseract-ocr-spa tesseract-ocr-eng pulseaudio-utils libmagic1t64 kdeconnect
# Programas de Linux para la vista de PC. Firefox sale del repositorio de Mozilla (el de Ubuntu es un snap).
install -d /etc/apt/keyrings
curl -fsSL https://packages.mozilla.org/apt/repo-signing-key.gpg -o /etc/apt/keyrings/packages.mozilla.org.asc
echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" > /etc/apt/sources.list.d/mozilla.list
printf 'Package: firefox*\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' > /etc/apt/preferences.d/mozilla
apt-get update
apt-get install -y --no-install-recommends --allow-downgrades firefox pcmanfm mousepad foot gnome-calculator
rm -f /usr/share/applications/footclient.desktop /usr/share/applications/foot-server.desktop
python3 -m venv --system-site-packages /opt/beyond-env
/opt/beyond-env/bin/python -m pip install --no-cache-dir -r requirements-ml.txt -r requirements-whatsapp.txt
/opt/beyond-env/bin/python -c 'from neonize import NewClient; import segno'
# Migra una instalación anterior (usuario "aurora") sin perder sus archivos
if id aurora &>/dev/null && ! id beyondos &>/dev/null; then
  systemctl disable --now aurora.service 2>/dev/null || true
  loginctl terminate-user aurora 2>/dev/null || true
  sleep 2
  usermod -l beyondos -d /home/beyondos -m aurora
  groupmod -n beyondos aurora
  ln -sfn /home/beyondos /home/aurora  # rutas guardadas antes del cambio de nombre
fi
id beyondos &>/dev/null || useradd -m -s /bin/bash beyondos
for group in video input render netdev audio bluetooth; do
  if getent group "$group" >/dev/null; then usermod -aG "$group" beyondos; fi
done
install -d /opt/beyondos
install -d -o beyondos -g beyondos /home/beyondos/{Documents,Downloads,Music,Pictures,Videos}
cp -r assets BeyondUI apps desktop /opt/beyondos/
chmod -R a+rX /opt/beyondos/{assets,BeyondUI,apps,desktop}
install -m 644 *.py *.qml wallpaper.jpg /opt/beyondos/
sh bake.sh /opt/beyondos
# Número de compilación (solo en imágenes del workflow) e instalador de betas.
[ -z "${BEYOND_BUILD:-}" ] || printf '{"build": %d}\n' "$BEYOND_BUILD" > /opt/beyondos/build.json
install -m 755 tools/update.py /usr/local/sbin/beyondos-update
cat > /etc/systemd/system/beyondos-update@.service <<'S'
[Unit]
Description=Actualización beta %i de BeyondOS
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/beyondos-update %i
S
if [ -d /opt/aurora ] && [ ! -L /opt/aurora ]; then
  mv /opt/aurora /opt/aurora.bak
  ln -s /opt/beyondos /opt/aurora  # rutas guardadas antes del cambio de nombre
fi
rm -f /etc/systemd/system/aurora.service /etc/polkit-1/rules.d/50-aurora.rules /etc/netplan/99-aurora.yaml

cat > /etc/polkit-1/rules.d/50-beyondos.rules <<'R'
polkit.addRule(function(action, subject) {
  if (subject.user == "beyondos" && action.id == "org.freedesktop.systemd1.manage-units" &&
      action.lookup("verb") == "start" && /^beyondos-update@[0-9]+\.service$/.test(action.lookup("unit"))) return polkit.Result.YES;
  if (subject.user == "beyondos" && (action.id.indexOf("org.freedesktop.NetworkManager.") == 0 ||
      action.id.indexOf("org.freedesktop.login1.power-off") == 0 ||
      action.id.indexOf("org.freedesktop.login1.suspend") == 0 ||
      action.id.indexOf("net.hadess.PowerProfiles") == 0 ||
      action.id.indexOf("org.freedesktop.UPower.PowerProfiles") == 0)) return polkit.Result.YES;
});
R
cat > /etc/systemd/system/beyondos.service <<'S'
[Unit]
Description=BeyondOS shell
After=systemd-user-sessions.service NetworkManager.service
Conflicts=getty@tty1.service

[Service]
User=beyondos
PAMName=login
TTYPath=/dev/tty1
StandardInput=tty
StandardOutput=journal
StandardError=journal
Environment=QSG_RENDER_LOOP=threaded QSG_RHI_BACKEND=opengl QSG_INFO=1 QT_QPA_PLATFORM=eglfs QT_QPA_EGLFS_INTEGRATION=eglfs_kms XDG_SESSION_TYPE=wayland
ExecStart=/usr/bin/dbus-run-session /opt/beyond-env/bin/python /opt/beyondos/main.py
Restart=on-failure
Nice=-5

[Install]
WantedBy=multi-user.target
S
# NetworkManager pasa a gestionar la red (puede cortar una sesión SSH al reiniciar)
printf 'network:\n  version: 2\n  renderer: NetworkManager\n' > /etc/netplan/99-beyondos.yaml
chmod 600 /etc/netplan/99-beyondos.yaml
systemctl disable display-manager.service 2>/dev/null || true
systemctl daemon-reload
systemctl enable NetworkManager bluetooth beyondos
echo "Listo. Reinicia con: sudo reboot"

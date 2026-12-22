#!/bin/bash
# Imagen de BeyondOS para Raspberry Pi 4/5 a partir de Ubuntu Server 24.04 arm64.
# Se ejecuta como root en un Linux arm64:  sudo bash tools/build-image.sh  → out/beyondos-rpi-arm64.img.xz
set -euo pipefail
[ "$EUID" -eq 0 ] && [ "$(uname -m)" = aarch64 ] || { echo "Hace falta root en un Linux arm64"; exit 1; }
src=$(cd "$(dirname "$0")/.." && pwd)
base=https://cdimage.ubuntu.com/releases/24.04/release
work="$src/out"; root="$work/root"; img="$work/beyondos-rpi-arm64.img"
mkdir -p "$root"
cd "$work"
curl -fsSLO "$base/SHA256SUMS"
file=$(awk '/preinstalled-server-arm64\+raspi\.img\.xz$/ {sub(/^\*/, "", $2); print $2}' SHA256SUMS | tail -1)
curl -fSLO "$base/$file"
grep -F "$file" SHA256SUMS | sha256sum -c -
xz -dc "$file" > "$img"
rm "$file"
truncate -s +6G "$img"
echo ', +' | sfdisk -N 2 "$img"
loop=$(losetup -fP --show "$img")
cleanup() {
  umount -R "$root" 2>/dev/null || true
  losetup -d "$loop" 2>/dev/null || true
}
trap cleanup EXIT
e2fsck -fy "${loop}p2" || [ $? -le 1 ]
resize2fs "${loop}p2"
mount "${loop}p2" "$root"
mkdir -p "$root/boot/firmware"
mount "${loop}p1" "$root/boot/firmware"
for dir in dev dev/pts proc sys; do mount --bind "/$dir" "$root/$dir"; done
# Red dentro del chroot, sin tocar el enlace original; y ningún servicio arranca al instalar.
mv "$root/etc/resolv.conf" "$root/etc/resolv.conf.orig"
cp /etc/resolv.conf "$root/etc/resolv.conf"
printf '#!/bin/sh\nexit 101\n' > "$root/usr/sbin/policy-rc.d"; chmod +x "$root/usr/sbin/policy-rc.d"
mkdir "$root/root/beyondos"
git -c safe.directory="$src" -C "$src" archive HEAD | tar -x -C "$root/root/beyondos"
chroot "$root" env DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 bash /root/beyondos/install.sh
# Comprobaciones desde dentro: los enlaces absolutos no se resuelven desde fuera.
chroot "$root" test -e /etc/systemd/system/multi-user.target.wants/beyondos.service
chroot "$root" test -x /usr/bin/firefox
version=$(chroot "$root" dpkg-query -W -f='${Version}' firefox)
echo "Firefox $version"
[[ $version != *snap* ]]
chroot "$root" apt-get clean
rm -rf "$root/root/beyondos" "$root/usr/sbin/policy-rc.d" "$root/var/lib/apt/lists"/*
mv "$root/etc/resolv.conf.orig" "$root/etc/resolv.conf"
fstrim "$root" || true
umount -R "$root"
losetup -d "$loop"
trap - EXIT
xz -T0 -6 "$img"
sha256sum "$(basename "$img").xz" > "$(basename "$img").xz.sha256"

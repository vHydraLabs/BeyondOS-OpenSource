#!/bin/bash
# Imágenes de BeyondOS desde Ubuntu 24.04. Como root en un Linux de la misma arquitectura:  sudo bash tools/build-image.sh
#   aarch64 → out/beyondos-rpi-arm64.img.xz (Raspberry Pi 4/5)
#   x86_64  → out/beyondos-pc-x64.img.xz    (PC, arranque UEFI o BIOS)
set -euo pipefail
arch=$(uname -m)
[ "$EUID" -eq 0 ] && [[ $arch == aarch64 || $arch == x86_64 ]] || { echo "Hace falta root en un Linux arm64 o x86_64"; exit 1; }
src=$(cd "$(dirname "$0")/.." && pwd)
work="$src/out"; root="$work/root"
mkdir -p "$root"
cd "$work"
if [ "$arch" = aarch64 ]; then
  base=https://cdimage.ubuntu.com/releases/24.04/release
  img="$work/beyondos-rpi-arm64.img"
  curl -fsSLO "$base/SHA256SUMS"
  file=$(awk '/preinstalled-server-arm64\+raspi\.img\.xz$/ {sub(/^\*/, "", $2); print $2}' SHA256SUMS | tail -1)
  curl -fSLO "$base/$file"
  grep -F "$file" SHA256SUMS | sha256sum -c -
  xz -dc "$file" > "$img"
  rm "$file"
  truncate -s +6G "$img"
  echo ', +' | sfdisk -N 2 "$img"
  rootpart=2; extra=("1:boot/firmware")
else
  base=https://cloud-images.ubuntu.com/noble/current
  img="$work/beyondos-pc-x64.img"
  file=noble-server-cloudimg-amd64.img
  curl -fsSLO "$base/SHA256SUMS"
  curl -fSLO "$base/$file"
  grep -E "[ *]$file\$" SHA256SUMS | sha256sum -c -
  qemu-img convert -O raw "$file" "$img"
  rm "$file"
  truncate -s +8G "$img"
  sgdisk -e "$img"
  echo ', +' | sfdisk -N 1 "$img"
  rootpart=1; extra=("16:boot" "15:boot/efi")
fi
loop=$(losetup -fP --show "$img")
cleanup() {
  umount -R "$root" 2>/dev/null || true
  losetup -d "$loop" 2>/dev/null || true
}
trap cleanup EXIT
e2fsck -fy "${loop}p$rootpart" || [ $? -le 1 ]
resize2fs "${loop}p$rootpart"
mount "${loop}p$rootpart" "$root"
for entry in "${extra[@]}"; do
  mkdir -p "$root/${entry#*:}"
  mount "${loop}p${entry%%:*}" "$root/${entry#*:}"
done
for dir in dev dev/pts proc sys; do mount --bind "/$dir" "$root/$dir"; done
# Red dentro del chroot, sin tocar el enlace original; y ningún servicio arranca al instalar.
mv "$root/etc/resolv.conf" "$root/etc/resolv.conf.orig"
cp /etc/resolv.conf "$root/etc/resolv.conf"
printf '#!/bin/sh\nexit 101\n' > "$root/usr/sbin/policy-rc.d"; chmod +x "$root/usr/sbin/policy-rc.d"
mkdir "$root/root/beyondos"
git -c safe.directory="$src" -C "$src" archive HEAD | tar -x -C "$root/root/beyondos"
chroot "$root" env DEBIAN_FRONTEND=noninteractive LANG=C.UTF-8 BEYOND_BUILD="${BEYOND_BUILD:-}" bash /root/beyondos/install.sh
if [ "$arch" = aarch64 ]; then
# Solo en la imagen de la Pi: CPU a frecuencia máxima y un informe legible en la tarjeta desde cualquier PC.
install -m 755 "$src/tools/pi-report.sh" "$root/usr/local/sbin/beyondos-report"
cat > "$root/etc/systemd/system/beyondos-performance.service" <<'S'
[Unit]
Description=CPU a frecuencia máxima
[Service]
Type=oneshot
ExecStart=/bin/sh -c 'for f in /sys/devices/system/cpu/cpu*/cpufreq/scaling_governor; do echo performance > $f; done'
[Install]
WantedBy=multi-user.target
S
cat > "$root/etc/systemd/system/beyondos-report.service" <<'S'
[Unit]
Description=Informe de rendimiento de BeyondOS
[Service]
ExecStart=/usr/local/sbin/beyondos-report
Nice=10
[Install]
WantedBy=multi-user.target
S
chroot "$root" systemctl enable beyondos-performance beyondos-report
else
# PC real: núcleo y firmware completos (la imagen de nube trae los de máquina virtual).
chroot "$root" env DEBIAN_FRONTEND=noninteractive apt-get install -y linux-generic linux-firmware
rm -f "$root/etc/default/grub.d/40-force-partuuid.cfg" "$root/etc/default/grub.d/50-cloudimg-settings.cfg"
chroot "$root" update-grub
! grep -q '/dev/loop' "$root/boot/grub/grub.cfg"
# Mismo usuario de mantenimiento que en la Pi, pero sin entrada por SSH.
mkdir -p "$root/var/lib/cloud/seed/nocloud"
echo 'instance-id: beyondos-pc' > "$root/var/lib/cloud/seed/nocloud/meta-data"
cat > "$root/var/lib/cloud/seed/nocloud/user-data" <<'S'
#cloud-config
chpasswd:
  expire: true
  users:
    - {name: ubuntu, password: ubuntu, type: text}
ssh_pwauth: false
S
fi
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

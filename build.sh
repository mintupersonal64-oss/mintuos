#!/bin/bash
# mintuOS ISO builder
# Usage:  sudo ./build.sh desktop | server | all
# Needs a Debian 13 (trixie) host - real machine, VM, or WSL2 "Debian".
set -euo pipefail

VERSION="1.0"
EDITION="${1:-}"
ROOT="$(cd "$(dirname "$0")" && pwd)"
# Build on a native Linux filesystem (building on /mnt/c under WSL breaks live-build)
WORK="${MINTUOS_WORK:-/var/tmp/mintuos-build}"
OUT="${MINTUOS_OUT:-$ROOT/out}"

die() { echo "ERROR: $*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || die "run with sudo:  sudo ./build.sh $EDITION"
case "$EDITION" in desktop|server|all) ;; *) die "usage: sudo ./build.sh desktop|server|all" ;; esac

if ! grep -q 'VERSION_CODENAME=trixie' /etc/os-release 2>/dev/null; then
  echo "WARNING: host is not Debian 13 (trixie). Builds work best on trixie." >&2
fi

if ! command -v lb >/dev/null; then
  apt-get update
  apt-get install -y live-build debootstrap
fi

build_one() {
  local ed="$1"
  local W="$WORK/$ed"
  local splash="quiet"
  local gui="false"
  [ "$ed" = desktop ] && { splash="quiet splash"; gui="true"; }

  echo "=== Building mintuOS $VERSION ($ed) in $W ==="
  if [ -d "$W" ]; then (cd "$W" && lb clean --purge >/dev/null 2>&1 || true); rm -rf "$W"; fi
  mkdir -p "$W" "$OUT"
  cd "$W"

  lb config \
    --mode debian \
    --distribution trixie \
    --architectures amd64 \
    --archive-areas "main contrib non-free non-free-firmware" \
    --binary-images iso-hybrid \
    --bootloaders "syslinux,grub-efi" \
    --debian-installer live \
    --debian-installer-distribution trixie \
    --debian-installer-gui "$gui" \
    --firmware-binary true \
    --firmware-chroot true \
    --security true \
    --updates true \
    --iso-application "mintuOS" \
    --iso-publisher "mintuOS Project" \
    --iso-volume "mintuOS_${ed}" \
    --image-name "mintuOS-${ed}" \
    --bootappend-live "boot=live components ${splash} username=mintu hostname=mintuos locales=en_US.UTF-8"

  # Merge shared + edition files into the live-build config tree
  for src in "$ROOT/shared" "$ROOT/$ed"; do
    [ -d "$src/package-lists" ]  && cp -a "$src/package-lists/."  config/package-lists/
    [ -d "$src/hooks" ]          && { mkdir -p config/hooks/live; cp -a "$src/hooks/." config/hooks/live/; }
    [ -d "$src/includes.chroot" ] && { mkdir -p config/includes.chroot; cp -a "$src/includes.chroot/." config/includes.chroot/; }
  done

  # Files edited on Windows may have CRLF endings and lose the exec bit
  find config/hooks config/includes.chroot config/package-lists -type f \
    \( -name '*.hook.*' -o -name '*.list.*' -o -path '*/bin/*' -o -path '*/sbin/*' -o -name '*.conf' -o -name '*.txt' -o -name '*.rules' -o -name '*.desktop' -o -name '*.service' -o -name '*.timer' -o -name '*.cfg' \) \
    -exec sed -i 's/\r$//' {} +
  chmod +x config/hooks/live/* 2>/dev/null || true
  find config/includes.chroot -path '*/bin/*' -type f -exec chmod 755 {} + 2>/dev/null || true

  lb build 2>&1 | tee "$W/build.log"

  local iso
  iso="$(ls -1 "$W"/*.iso 2>/dev/null | head -n1 || true)"
  [ -n "$iso" ] || die "no ISO produced for $ed - see $W/build.log"
  local final="$OUT/mintuOS-${VERSION}-${ed}-amd64.iso"
  cp "$iso" "$final"
  (cd "$OUT" && sha256sum "$(basename "$final")" > "$(basename "$final").sha256")
  echo "=== Done: $final ==="
}

if [ "$EDITION" = all ]; then
  build_one desktop
  build_one server
else
  build_one "$EDITION"
fi

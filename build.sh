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

# Check every package name in config/package-lists against Debian 13 (main,
# contrib, non-free, non-free-firmware + updates + security). Names that do not
# exist are removed and logged, so one wrong name cannot stop the whole build.
# Uses a private apt state dir - the build host's own apt setup is not touched.
CHK=/tmp/mintuos-aptcheck
APTO=(-o "Dir::Etc::SourceList=$CHK/sources.list" -o "Dir::Etc::SourceParts=/nonexistent"
      -o "Dir::State::Lists=$CHK/lists" -o "Dir::Cache=$CHK/cache" -o "Debug::NoLocking=1")
prepare_check() {
  [ -f "$CHK/ready" ] && return 0
  [ -f /usr/share/keyrings/debian-archive-keyring.gpg ] || { echo "NOTE: no Debian keyring - skipping package name check"; return 1; }
  mkdir -p "$CHK/lists/partial" "$CHK/cache/archives/partial"
  local K=/usr/share/keyrings/debian-archive-keyring.gpg
  cat > "$CHK/sources.list" <<EOF
deb [signed-by=$K] http://deb.debian.org/debian trixie main contrib non-free non-free-firmware
deb [signed-by=$K] http://deb.debian.org/debian trixie-updates main contrib non-free non-free-firmware
deb [signed-by=$K] http://security.debian.org/debian-security trixie-security main contrib non-free non-free-firmware
EOF
  apt-get "${APTO[@]}" update -qq && touch "$CHK/ready"
}
check_package_lists() {
  local report="$1"; : > "$report"
  prepare_check || return 0
  local f p
  for f in config/package-lists/*.list.chroot; do
    [ -f "$f" ] || continue
    while read -r p; do
      case "$p" in ''|'#'*) continue ;; esac
      if ! apt-cache "${APTO[@]}" show "$p" >/dev/null 2>&1; then
        echo "MISSING  $p  (in $(basename "$f")) - skipped" | tee -a "$report"
        sed -i "/^[[:space:]]*$(printf '%s' "$p" | sed 's|[].[*^$/+]|\\&|g')[[:space:]]*\$/d" "$f"
      fi
    done < <(sed 's/\r$//' "$f")
  done
  [ -s "$report" ] || echo "all package names OK" | tee "$report"
}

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

  echo "=== Checking package names against Debian 13 ==="
  check_package_lists "$W/missing-packages.txt"
  mkdir -p config/includes.chroot/usr/share/mintuos
  cp "$W/missing-packages.txt" config/includes.chroot/usr/share/mintuos/build-missing-packages.txt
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

#!/usr/bin/env bash
# Build Jana 4S .deb (gzip, for old dpkg) and copy it into the Cydia repo folder
# of WA4s.67 (that folder is the site https://iphone4s6767.github.io/).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
: "${THEOS:?THEOS is not set}"
WORK="${WORK:-/root/build/jana4s}"
REPO="${REPO:-$ROOT/../WA4s.67/repo}"
mkdir -p "$WORK"
rsync -a --delete --exclude .theos --exclude packages --exclude build --exclude .git "$ROOT/" "$WORK/"
find "$WORK" -path "$WORK/.theos" -prune -o -type d -exec chmod 0755 {} +
find "$WORK" -path "$WORK/.theos" -prune -o -type f -exec chmod 0644 {} +
chmod 0755 "$WORK"/layout/DEBIAN/postinst "$WORK"/layout/DEBIAN/postrm
cd "$WORK"
make package -j2 FINALPACKAGE=1 THEOS_PLATFORM_DEB_COMPRESSION_TYPE=gzip
DEB="$(ls -t packages/*.deb | head -1)"
mkdir -p "$REPO/debs"
cp "$DEB" "$REPO/debs/"
echo "DEB: $REPO/debs/$(basename "$DEB")"

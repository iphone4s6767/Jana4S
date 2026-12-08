#!/usr/bin/env bash
# Build Jana 4S as .ipa. Run inside WSL. Builds a copy on the Linux filesystem.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
: "${THEOS:?THEOS is not set}"
WORK="${WORK:-/root/build/jana4s}"
mkdir -p "$WORK"
rsync -a --delete --exclude .theos --exclude packages --exclude build --exclude .git "$ROOT/" "$WORK/"
find "$WORK" -path "$WORK/.theos" -prune -o -type d -exec chmod 0755 {} +
find "$WORK" -path "$WORK/.theos" -prune -o -type f -exec chmod 0644 {} +
cd "$WORK"
make clean >/dev/null
make -j2 FINALPACKAGE=1
APP=""
for c in .theos/obj/Jana4S.app .theos/obj/debug/Jana4S.app; do [ -f "$c/Info.plist" ] && { APP="$c"; break; }; done
[ -n "$APP" ] || { echo "Jana4S.app not found" >&2; exit 1; }
VERSION="$(grep '^Version:' control | awk '{print $2}')"
OUT="$ROOT/build"; STAGE="$(mktemp -d)"
mkdir -p "$OUT" "$STAGE/Payload"
cp -R "$APP" "$STAGE/Payload/"
rm -rf "$STAGE/Payload/Jana4S.app/"*.dSYM
ldid -S"$WORK/entitlements.plist" "$STAGE/Payload/Jana4S.app/Jana4S"
rm -f "$OUT/Jana4S-$VERSION.ipa"
( cd "$STAGE" && zip -qr "$OUT/Jana4S-$VERSION.ipa" Payload )
rm -rf "$STAGE"
echo "IPA: $OUT/Jana4S-$VERSION.ipa"

#!/bin/zsh
# Builds an unsigned Release IPA of Anchor for SideStore, which signs it on the phone with your
# own Apple ID. Signing is switched off on the command line only; project settings are unchanged.
# Output: build/Anchor.ipa (git-ignored).
set -euo pipefail
cd "$(dirname "$0")/.."

DD="${TMPDIR:-/tmp}/anchor-ipa-dd"
OUT="build"

APP="$DD/Build/Products/Release-iphoneos/Anchor.app"
LOG="$DD/build.log"
mkdir -p "$DD"
rm -rf "$APP"

if ! xcodebuild build \
  -project Anchor.xcodeproj \
  -scheme Anchor \
  -configuration Release \
  -destination 'generic/platform=iOS' \
  -derivedDataPath "$DD" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" > "$LOG" 2>&1; then
  grep -E "error:" "$LOG" | head -20 >&2
  echo "Build failed; full log: $LOG" >&2
  exit 1
fi
[[ -d "$APP" ]] || { echo "Build produced no app: $APP" >&2; exit 1; }

rm -rf "$OUT/Payload" "$OUT/Anchor.ipa"
mkdir -p "$OUT/Payload"
cp -R "$APP" "$OUT/Payload/"
(cd "$OUT" && zip -qry Anchor.ipa Payload && rm -rf Payload)
echo "Wrote $OUT/Anchor.ipa ($(du -h "$OUT/Anchor.ipa" | cut -f1))"

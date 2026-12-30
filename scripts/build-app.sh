#!/bin/zsh
# Builds "Focus Budget.app" from the Swift package.
#   scripts/build-app.sh                 direct build (hardened runtime, not sandboxed), release
#   scripts/build-app.sh store           Mac App Store flavour (sandbox entitlements, -DSTORE)
#   CONFIG=debug scripts/build-app.sh    debug build
#   SIGN_ID="Developer ID Application: Name (TEAM)" scripts/build-app.sh   real signing; default is ad-hoc
set -euo pipefail
cd "$(dirname "$0")/.."

VARIANT="${1:-direct}"
CONFIG="${CONFIG:-release}"
SIGN_ID="${SIGN_ID:--}"
FLAGS=()
ENTITLEMENTS="Resources/FocusBudget-Direct.entitlements"
if [[ "$VARIANT" == "store" ]]; then FLAGS+=(-Xswiftc -DSTORE); ENTITLEMENTS="Resources/FocusBudget-Store.entitlements"; fi

swift build -c "$CONFIG" "${FLAGS[@]}"
BIN="$(swift build -c "$CONFIG" "${FLAGS[@]}" --show-bin-path)/FocusBudget"

APP="build/Focus Budget.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/FocusBudget"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/PrivacyInfo.xcprivacy "$APP/Contents/Resources/PrivacyInfo.xcprivacy"
cp -R Sources/FocusBudget/Resources/Scenes "$APP/Contents/Resources/Scenes"
cp -R Sources/FocusBudget/Resources/Fonts "$APP/Contents/Resources/Fonts"

ICONSET="$(mktemp -d)/AppIcon.iconset"
mkdir -p "$ICONSET"
for S in 16 32 128 256 512; do
  cp "Resources/AppIcon/$S.png" "$ICONSET/icon_${S}x${S}.png"
  cp "Resources/AppIcon/$((S * 2)).png" "$ICONSET/icon_${S}x${S}@2x.png"
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --options runtime --entitlements "$ENTITLEMENTS" --sign "$SIGN_ID" "$APP"
echo "Built: $APP ($VARIANT, $CONFIG, signed with ${SIGN_ID/#-/ad-hoc})"

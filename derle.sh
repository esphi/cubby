#!/bin/bash
# Builds and signs build/Cubby.app.
# Usage: ./derle.sh [ac]        build (ac = open it)
#        ./derle.sh yayin       Developer ID signed + notarized build/Cubby-<version>.dmg
set -euo pipefail
cd "$(dirname "$0")"
MODE="${1:-}"

swift build -c release
BIN="$(swift build -c release --show-bin-path)/Kutu"

APP=build/Cubby.app
rm -rf "$APP" build/Kutu.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$APP/Contents/Frameworks"
cp "$BIN" "$APP/Contents/MacOS/Cubby"
cp Kaynak/Info.plist "$APP/Contents/Info.plist"
cp Kaynak/veri/* "$APP/Contents/Resources/"
cp Kaynak/ikon/Cubby.icns "$APP/Contents/Resources/"
mkdir -p "$APP/Contents/Resources/maskot"
cp -R Kaynak/maskot/*.png Kaynak/maskot/govde Kaynak/maskot/kose Kaynak/maskot/tam "$APP/Contents/Resources/maskot/"
cp -R Kaynak/*.lproj "$APP/Contents/Resources/"
# Sparkle (otomatik güncelleme) çerçevesi uygulamanın içinde durur.
ditto .build/artifacts/sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework "$APP/Contents/Frameworks/Sparkle.framework"
install_name_tool -add_rpath @executable_path/../Frameworks "$APP/Contents/MacOS/Cubby" 2>/dev/null || true

# Sertifikan yoksa yerel imza (-): çalışır, ama her derlemede macOS izinleri yeniden sorar.
IMZA="${CUBBY_IMZA:-}"
if [[ "$MODE" == "yayin" ]]; then
  IMZA="${IMZA:-Developer ID Application}"
  security find-identity -v -p codesigning | grep -q "Developer ID Application" \
    || { echo "Developer ID Application sertifikası yok: Xcode > Ayarlar > Hesaplar > Sertifikaları yönet > + Developer ID Application"; exit 1; }
elif [[ -z "$IMZA" ]]; then
  if security find-identity -v -p codesigning | grep -q "Apple Development"; then IMZA="Apple Development"; else IMZA="-"; fi
fi
TS=(); [[ "$MODE" == "yayin" ]] && TS=(--timestamp)

# Sparkle'ın parçaları içten dışa imzalanır (Sparkle belgesindeki sıra).
SP="$APP/Contents/Frameworks/Sparkle.framework/Versions/B"
codesign --force --options runtime ${TS[@]+"${TS[@]}"} --sign "$IMZA" "$SP/XPCServices/Installer.xpc"
codesign --force --options runtime ${TS[@]+"${TS[@]}"} --preserve-metadata=entitlements --sign "$IMZA" "$SP/XPCServices/Downloader.xpc"
codesign --force --options runtime ${TS[@]+"${TS[@]}"} --sign "$IMZA" "$SP/Autoupdate"
codesign --force --options runtime ${TS[@]+"${TS[@]}"} --sign "$IMZA" "$SP/Updater.app"
codesign --force --options runtime ${TS[@]+"${TS[@]}"} --sign "$IMZA" "$APP/Contents/Frameworks/Sparkle.framework"
codesign --force --options runtime ${TS[@]+"${TS[@]}"} --entitlements Kaynak/Kutu.entitlements --sign "$IMZA" "$APP"
codesign --verify --deep --strict "$APP"

echo "hazır: $APP"

if [[ "$MODE" == "yayin" ]]; then
  VER=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$APP/Contents/Info.plist")
  DMG="build/Cubby-$VER.dmg"
  STAGE=$(mktemp -d)
  ditto "$APP" "$STAGE/Cubby.app"
  ln -s /Applications "$STAGE/Applications"
  rm -f "$DMG"
  hdiutil create -volname "Cubby" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
  rm -rf "$STAGE"
  codesign --force --timestamp --sign "$IMZA" "$DMG"
  # Noter girişi bir kez: xcrun notarytool store-credentials cubby --apple-id <e-posta> --team-id 7255Q3NA5B
  xcrun notarytool submit "$DMG" --keychain-profile "${CUBBY_NOTER:-cubby}" --wait
  xcrun stapler staple "$DMG"
  spctl -a -t open --context context:primary-signature -v "$DMG"
  # Güncelleme listesi: DMG'yi imzalar, build/guncelleme/appcast.xml yazar (gizli anahtar Anahtar Zinciri'nde).
  mkdir -p build/guncelleme && cp "$DMG" build/guncelleme/
  .build/artifacts/sparkle/Sparkle/bin/generate_appcast \
    --download-url-prefix "https://github.com/esphi/cubby/releases/download/v$VER/" build/guncelleme
  echo "yayın: $DMG + build/guncelleme/appcast.xml (ikisini GitHub sürümüne yükle)"
fi

if [[ "$MODE" == "ac" ]]; then
  pkill -x Kutu 2>/dev/null || true
  pkill -x Cubby 2>/dev/null || true
  sleep 0.3
  open "$APP"
fi

#!/bin/sh
# Build Muse Bridge.app + DMG. Run from the project folder on the Mac.
set -e
cd "$(dirname "$0")"
APP="dist/Muse Bridge.app"
rm -rf dist dmg-staging "Muse Bridge.dmg"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp MuseBridge/Info.plist "$APP/Contents/Info.plist"

# Icon: Dev's supplied .icns if present, else draw the bridge mark
if [ -f AppIcon.icns ]; then
  cp AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
elif [ -f AppIcon.icns.b64 ]; then
  base64 -D -i AppIcon.icns.b64 -o "$APP/Contents/Resources/AppIcon.icns"
  echo "icon: using supplied AppIcon.icns"
else
swift MuseBridge/make-icon.swift icon-1024.png
mkdir -p AppIcon.iconset
for s in 16 32 64 128 256 512; do
  sips -z $s $s icon-1024.png --out "AppIcon.iconset/icon_${s}x${s}.png" >/dev/null
  d=$((s*2))
  sips -z $d $d icon-1024.png --out "AppIcon.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf AppIcon.iconset icon-1024.png
fi

swiftc -O -wmo -parse-as-library -target arm64-apple-macosx14.0 \
  -o "$APP/Contents/MacOS/MuseBridge" \
  MuseBridge/main.swift \
  -framework SwiftUI -framework WebKit -framework AppKit

strip "$APP/Contents/MacOS/MuseBridge" || true
# Ad-hoc sign so macOS lets it run locally without a developer account.
codesign --force --deep --sign - "$APP" || true

mkdir -p dmg-staging
cp -R "$APP" dmg-staging/
ln -s /Applications dmg-staging/Applications
cp README.txt dmg-staging/README.txt
hdiutil create -volname "Muse Bridge" -srcfolder dmg-staging -ov -format UDZO "Muse Bridge.dmg"
rm -rf dmg-staging
echo "BUILT: $(pwd)/Muse Bridge.dmg"
ls -lh "Muse Bridge.dmg" "$APP/Contents/MacOS/MuseBridge"

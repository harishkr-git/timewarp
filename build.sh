#!/bin/zsh
# Build TimeWarp.app, run unit tests, and (with --install) install to /Applications and launch.
set -euo pipefail
cd "$(dirname "$0")"
APP=build/TimeWarp.app
rm -rf build && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

echo "▸ Unit tests"
swiftc -swift-version 5 -O Sources/TimeLogic.swift Sources/WorldData.swift Tests/main.swift -o build/tests
./build/tests

echo "▸ Compiling app"
swiftc -swift-version 5 -O -target arm64-apple-macos13.0 \
  Sources/TimeLogic.swift Sources/WorldData.swift Sources/DockIcon.swift Sources/Views.swift Sources/PanelController.swift Sources/main.swift \
  -o "$APP/Contents/MacOS/TimeWarp"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp /usr/share/zoneinfo/zone.tab "$APP/Contents/Resources/zone.tab"   # IANA country → time zone table

echo "▸ Icon"
"$APP/Contents/MacOS/TimeWarp" --render-iconset build/AppIcon.iconset
iconutil -c icns build/AppIcon.iconset -o "$APP/Contents/Resources/AppIcon.icns"

codesign --force --deep -s - "$APP"
echo "✓ Built $APP"

if [[ "${1:-}" == "--install" ]]; then
  DEST=/Applications
  [[ -w $DEST ]] || DEST="$HOME/Applications"
  mkdir -p "$DEST"
  pkill -x TimeWarp 2>/dev/null && sleep 0.5 || true
  rm -rf "$DEST/TimeWarp.app"
  cp -R "$APP" "$DEST/"
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$DEST/TimeWarp.app" || true
  open "$DEST/TimeWarp.app"
  echo "✓ Installed to $DEST/TimeWarp.app and launched"
fi

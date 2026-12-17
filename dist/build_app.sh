#!/bin/zsh
# SwiftPM 릴리스 빌드 + .app 번들 조립 + ad-hoc 서명 (src/ 옆에서 실행)
set -e
# $0 may be relative: resolve the two directories once, before any cd.
DIST="${0:A:h}"
SRC="$DIST/../src"
# CI stamps the git tag into the bundle; a local build keeps 0.1.0.
VERSION="${CCSWITCH_VERSION:-0.1.0}"
# A release tag reads v0.1.0; the bundle's two version fields should read 0.1.0.
VERSION="${VERSION#v}"
# CCSWITCH_BUILD_DIR moves every build product (SwiftPM scratch, .app, zip) to that
# folder. Set it to a local disk when the checkout is on SMB: codesign rejects a
# bundle freshly written there. Unset, products go to src/.build and dist/ as before.
OUT="${CCSWITCH_BUILD_DIR:-$DIST}"
SCRATCH="${CCSWITCH_BUILD_DIR:+$CCSWITCH_BUILD_DIR/swiftpm}"
SCRATCH="${SCRATCH:-$SRC/.build}"
mkdir -p "$OUT"
cd "$SRC"
swift build -c release --scratch-path "$SCRATCH"
APP="$OUT/ClaudeAPISwitch.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$SCRATCH/release/claude-switch" "$APP/Contents/MacOS/claude-switch"
# The app icon is drawn from dist/icon/draw_icon.swift on every build; the PNGs and the
# .icns are build products, not committed. Under set -e a failing swift or iconutil ends
# the build here with a nonzero exit, before the Info.plist, the signature and the zip.
mkdir -p "$APP/Contents/Resources"
ICONSET="$(mktemp -d)/AppIcon.iconset"
swift "$DIST/icon/draw_icon.swift" "$ICONSET"
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "${ICONSET:h}"
xattr -cs "$APP" 2>/dev/null || true   # codesign refuses bundles with Finder detritus
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key><string>claude-switch</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIdentifier</key><string>com.uhd.claudeapiswitch</string>
  <key>CFBundleName</key><string>ClaudeAPISwitch</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHumanReadableCopyright</key><string>Copyright (c) 2026 hwanyong, MIT license</string>
</dict>
</plist>
PLIST
# com.apple.provenance cannot be stripped, so --force signing warns; the bundle is
# still ad-hoc signed (linker does it), which is what install.sh relies on.
codesign --force -s - "$APP" || echo "note: codesign warned (provenance xattr); bundle is linker ad-hoc signed"
cd "$OUT"
rm -f ClaudeAPISwitch.app.zip
zip -qry ClaudeAPISwitch.app.zip ClaudeAPISwitch.app
echo "built: $APP (+ zip)"

#!/bin/sh
# Builds Yonder.app at build/Yonder.app (Apple Silicon). Installs nothing.
#
# Signing: Yonder needs no permissions, but macOS ties its Open at Login
# item to the app's signature, so a stable identity keeps it across
# updates. An ad-hoc signature changes with every build.
#   YONDER_SIGN_IDENTITY=<name>   sign with this identity
#   YONDER_SIGN_KEYCHAIN=<path>   ... found in this keychain
#   YONDER_SIGN_IDENTITY=-        sign ad hoc
# Without YONDER_SIGN_IDENTITY, the first Apple Development identity in your
# keychain is used, or ad hoc if there is none. The app is signed with the
# hardened runtime.
#   YONDER_BUILD_CONFIG=debug     a debug build, with the YONDER_DEV_* switches
set -eu

cd "$(dirname "$0")/.."

IDENTITY="${YONDER_SIGN_IDENTITY:-}"
KEYCHAIN="${YONDER_SIGN_KEYCHAIN:-}"
VERSION=$(cat VERSION)
CONFIG="${YONDER_BUILD_CONFIG:-release}"

swift build -c "$CONFIG" --arch arm64 --product Yonder

APP="build/Yonder.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# Redraw with: swift Icon/make-icon.swift Icon/AppIcon.icns
cp Icon/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp "$(swift build -c "$CONFIG" --arch arm64 --show-bin-path)/Yonder" "$APP/Contents/MacOS/Yonder"
# Release builds drop the linker's debug map: it names every object file by
# its full path on the Mac that built it, home folder included.
if [ "$CONFIG" = release ]; then
    strip -S "$APP/Contents/MacOS/Yonder"
fi

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Yonder</string>
    <key>CFBundleDisplayName</key><string>Yonder</string>
    <key>CFBundleIdentifier</key><string>app.yonder.breaks</string>
    <key>CFBundleExecutable</key><string>Yonder</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleVersion</key><string>${VERSION}</string>
    <key>CFBundleShortVersionString</key><string>${VERSION}</string>
    <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>LSApplicationCategoryType</key><string>public.app-category.healthcare-fitness</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
</dict>
</plist>
PLIST

if [ -z "$IDENTITY" ]; then
    IDENTITY=$(security find-identity -v -p codesigning | sed -n 's/.*"\(Apple Development: [^"]*\)".*/\1/p' | head -1)
fi
if [ -z "$IDENTITY" ] || [ "$IDENTITY" = "-" ]; then
    echo "Signing ad hoc." >&2
    codesign --force --sign - --options runtime --timestamp=none "$APP"
elif [ -n "$KEYCHAIN" ]; then
    codesign --force --sign "$IDENTITY" --keychain "$KEYCHAIN" --options runtime --timestamp=none "$APP"
else
    codesign --force --sign "$IDENTITY" --options runtime --timestamp=none "$APP"
fi
codesign --verify --verbose=1 "$APP"
echo "Built: $APP"

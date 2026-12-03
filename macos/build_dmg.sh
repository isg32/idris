#!/usr/bin/env bash
#
# Builds Idris for macOS (Apple Silicon): Idris-macOS-arm64.dmg to install
# it (drag Idris to Applications) and Idris-macOS-arm64.zip, the same app
# that installed copies download to update themselves
# (lib/platform/mac_updater.dart). Used by .github/workflows/release.yml
# and by hand, on a Mac.
#
# Inside Idris.app, as in the AppImage:
#   Contents/MacOS/Idris            the Flutter app
#   Contents/Frameworks/            Flutter, the plugins and libmpv
#   Contents/Resources/extractor/   the NewPipe helper (linux/extractor) with
#                                   a Java runtime trimmed to the modules it
#                                   needs (lib/platform/desktop_extractor.dart)
#
# Signed ad hoc, not with a Developer ID, so it isn't notarized: a copy
# downloaded by a browser is quarantined and macOS won't open it until it's
# allowed (see the README). curl doesn't quarantine what it downloads.
#
# Needs: Xcode, Flutter, a JDK 17 for this Mac's architecture (jlink).
#
# Usage: macos/build_dmg.sh [output dir]   (default: build/dmg)
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mkdir -p "${1:-$REPO/build/dmg}" && cd "${1:-$REPO/build/dmg}" && pwd)"
NAME=Idris-macOS-arm64
cd "$REPO"

if [ "$(uname -m)" != arm64 ]; then
  # The Java runtime is built for the Mac it's made on.
  echo "Build on an Apple Silicon Mac: the bundled Java runtime is arm64" >&2
  exit 1
fi

echo "== Flutter release build"
flutter build macos --release

echo "== NewPipe helper"
./linux/extractor/gradlew -p linux/extractor installDist -q

echo "== Idris.app"
APP="$OUT/Idris.app"
rm -rf "$APP"
ditto build/macos/Build/Products/Release/Idris.app "$APP"
HELPER="$APP/Contents/Resources/extractor"
mkdir -p "$HELPER"
cp -R linux/extractor/build/install/idris-extractor/lib "$HELPER/lib"

# The same modules as the AppImage's (see linux/build_appimage.sh).
jlink \
  --add-modules java.base,java.desktop,java.logging,java.net.http,java.scripting,jdk.crypto.ec,jdk.dynalink,jdk.unsupported \
  --strip-debug --no-header-files --no-man-pages --compress=2 \
  --output "$HELPER/runtime"

echo "== Signing (ad hoc)"
# Apple Silicon runs no unsigned code, and adding the helper broke the
# app's seal: sign the Java runtime's programs and libraries, then the app
# around them (Flutter's frameworks are already signed by the build).
find "$HELPER/runtime" -type f | while read -r f; do
  if file -b "$f" | grep -q Mach-O; then
    codesign --force --sign - --timestamp=none "$f"
  fi
done
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict "$APP"

echo "== $NAME.zip (the update)"
rm -f "$OUT/$NAME.zip"
ditto -c -k --sequesterRsrc --keepParent "$APP" "$OUT/$NAME.zip"

echo "== $NAME.dmg"
STAGE="$OUT/dmg-stage"
rm -rf "$STAGE" "$OUT/$NAME.dmg"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Idris.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname Idris -srcfolder "$STAGE" -ov -format UDZO "$OUT/$NAME.dmg" >/dev/null
rm -rf "$STAGE"

echo "Done: $OUT/$NAME.dmg ($(du -h "$OUT/$NAME.dmg" | cut -f1)), $OUT/$NAME.zip ($(du -h "$OUT/$NAME.zip" | cut -f1))"

#!/usr/bin/env bash
#
# Builds Idris for Intel Macs on macOS 10.14 Mojave and later:
# Idris-macOS-x86_64.dmg to install it (drag Idris to Applications) and
# Idris-macOS-x86_64.zip, the same app that installed copies download to
# update themselves (lib/platform/mac_updater.dart). Used by
# .github/workflows/release.yml and by hand, on a Mac.
#
# Mojave needs Flutter 3.32 (the last whose engine runs on 10.14), so run
# macos/mojave/prepare.sh first, and a Java runtime built for 10.12+:
# Temurin 17.0.17 for x64 (17.0.18 and later need macOS 11), given as
# JAVA_HOME. On Apple Silicon, that JDK runs under Rosetta.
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
# Needs: Xcode 16 or older (newer can't build for 10.14), Flutter 3.32,
# and JAVA_HOME set to Temurin 17.0.17 for x64 (jlink).
#
# Usage: macos/build_dmg.sh [output dir]   (default: build/dmg)
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$(mkdir -p "${1:-$REPO/build/dmg}" && cd "${1:-$REPO/build/dmg}" && pwd)"
NAME=Idris-macOS-x86_64
cd "$REPO"

JLINK="${JAVA_HOME:?Set JAVA_HOME to Temurin 17.0.17 for x64}/bin/jlink"
if [ "$(lipo -archs "$JAVA_HOME/bin/java")" != x86_64 ]; then
  # jlink makes a runtime for its own JDK's architecture.
  echo "JAVA_HOME must be an x64 JDK, for Intel Macs" >&2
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
"$JLINK" \
  --add-modules java.base,java.desktop,java.logging,java.net.http,java.scripting,jdk.crypto.ec,jdk.dynalink,jdk.unsupported \
  --strip-debug --no-header-files --no-man-pages --compress=2 \
  --output "$HELPER/runtime"

echo "== Signing (ad hoc)"
# Adding the helper broke the app's seal, and macOS refuses an app whose
# signature doesn't match: sign the Java runtime's programs and libraries,
# then the app around them (Flutter's frameworks are signed by the build).
find "$HELPER/runtime" -type f | while read -r f; do
  if file -b "$f" | grep -q Mach-O; then
    codesign --force --sign - --timestamp=none "$f"
  fi
done
codesign --force --sign - --timestamp=none "$APP"
codesign --verify --deep --strict "$APP"

echo "== Runs on Mojave?"
# Every program and library in the app, Flutter's, libmpv's, the plugins'
# and Java's, must be built for macOS 10.14 or older, or Mojave won't load
# it; checked here, as no Mojave Mac builds this.
python3 macos/check_min_macos.py "$APP" 10.14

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

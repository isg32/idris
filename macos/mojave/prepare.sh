#!/usr/bin/env bash
#
# Turns this checkout into the Mac app's source: Idris on Flutter 3.32
# (Dart 3.8), the last Flutter whose macOS engine runs on 10.14 Mojave,
# with the packages that version can use (pubspec_overrides.yaml) and
# files.dart for its older file_picker. The app's code is written to build
# with both this and the Flutter the phone and Linux apps use.
#
# Run from the repo root with Flutter 3.32 on the PATH, before
# macos/build_dmg.sh. It changes the working tree: run it in CI or a
# scratch checkout, not in one with work in it.
set -euo pipefail
cd "$(dirname "$0")/../.."

version="$(flutter --version --machine | python3 -c 'import json,sys;print(json.load(sys.stdin)["frameworkVersion"])')"
case "$version" in
  3.32.*) ;;
  *) echo "Flutter 3.32 is needed for the Mojave build, not $version" >&2; exit 1 ;;
esac

cp macos/mojave/pubspec_overrides.yaml pubspec_overrides.yaml
cp macos/mojave/files.dart lib/platform/files.dart
flutter pub get
# The committed database code comes from the newer drift_dev.
dart run build_runner build --delete-conflicting-outputs

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:idris/platform/mac_updater.dart';
import 'package:idris/platform/updater.dart';
import 'package:idris/platform/updater_channel.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('idris_mac_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  const zip = [0x50, 0x4b, 0x03, 0x04];

  /// An app bundle at [path] whose program says [version].
  Directory app(String path, String version) {
    final d = Directory(path);
    File('${d.path}/Contents/MacOS/Idris')
      ..createSync(recursive: true)
      ..writeAsStringSync(version);
    return d;
  }

  String version(String bundle) =>
      File('$bundle/Contents/MacOS/Idris').readAsStringSync();

  /// `ditto -x -k zip dir` unpacks the new Idris; [fail] makes it fail.
  RunCommand fakeRun({bool fail = false}) => (command, args) async {
    if (command == 'ditto') {
      if (fail) return ProcessResult(0, 1, '', 'damaged');
      app('${args.last}/Idris.app', 'new');
    }
    return ProcessResult(0, 0, '', '');
  };

  test('an update swaps the running app for the new one', () async {
    final running = app('${tmp.path}/Idris.app', 'old');
    final download = File('${tmp.path}/downloads/21.apk')
      ..createSync(recursive: true)
      ..writeAsBytesSync([...zip, 1, 2, 3]);
    final platform = MacUpdatePlatform(running.path, run: fakeRun());

    expect((await platform.check(download.path)).valid, isTrue);
    final result = platform.results.first;
    await platform.install(download.path);
    expect((await result).code, InstallResult.success);

    expect(version(running.path), 'new');
    expect(download.existsSync(), isFalse);
    // The replaced app is kept aside (it's still running) until tidied.
    expect(version('${tmp.path}/.Idris.app.old'), 'old');
    await platform.tidy();
    expect(
      tmp.listSync().map((e) => e.path.split('/').last),
      unorderedEquals(['Idris.app', 'downloads']),
    );
  });

  test('a failed unzip leaves the running app as it was', () async {
    final running = app('${tmp.path}/Idris.app', 'old');
    final download = File('${tmp.path}/21.apk')..writeAsBytesSync(zip);
    final platform = MacUpdatePlatform(running.path, run: fakeRun(fail: true));

    final result = platform.results.first;
    await platform.install(download.path);
    expect((await result).failed, isTrue);
    expect(version(running.path), 'old');
    expect(
      tmp.listSync().map((e) => e.path.split('/').last),
      isNot(contains(startsWith('.Idris'))),
    );
  });

  test('what isn\'t a zip is refused', () async {
    final page = File('${tmp.path}/page.html')..writeAsStringSync('<html>');
    final platform = MacUpdatePlatform('${tmp.path}/Idris.app');
    expect((await platform.check(page.path)).valid, isFalse);
  });

  test('only an installed app updates itself', () {
    expect(
      MacUpdatePlatform.bundleOf(
        '/Applications/Idris.app/Contents/MacOS/Idris',
      ),
      '/Applications/Idris.app',
    );
    expect(MacUpdatePlatform.bundleOf('/usr/local/bin/idris'), isNull);
    expect(MacUpdatePlatform.installable('/Applications/Idris.app'), isTrue);
    expect(
      MacUpdatePlatform.installable('/Users/me/Applications/Idris.app'),
      isTrue,
    );
    // Opened from the disk image, or translocated by Gatekeeper.
    expect(MacUpdatePlatform.installable('/Volumes/Idris/Idris.app'), isFalse);
    expect(
      MacUpdatePlatform.installable(
        '/private/var/folders/x/T/AppTranslocation/ABC/d/Idris.app',
      ),
      isFalse,
    );
    expect(
      MacUpdatePlatform.installable(
        '/Users/me/idris/build/macos/Build/Products/Release/Idris.app',
      ),
      isFalse,
    );
  });

  test('a Mac takes only its own build, never an APK', () {
    final manifest = {
      'version': '2.5.0',
      'apks': {
        'arm64-v8a': {
          'url': 'https://example.com/app.apk',
          'sha256': 'AA',
          'size': 1,
          'versionCode': 2022,
        },
      },
    };
    expect(UpdateRelease.fromManifest(manifest, 'macos-x86_64'), isNull);
    (manifest['apks']! as Map)['macos-x86_64'] = {
      'url': 'https://example.com/Idris-macOS-x86_64.zip',
      'sha256': 'BB',
      'size': 2,
      'versionCode': 22,
    };
    final r = UpdateRelease.fromManifest(manifest, 'macos-x86_64')!;
    expect(r.url, endsWith('.zip'));
    expect(r.versionCode, 22);
  });
}

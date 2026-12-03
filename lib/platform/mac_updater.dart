import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../features/settings/about_page.dart';
import 'updater_channel.dart';

/// Runs a command; replaced in tests, where there's no `ditto`.
typedef RunCommand = Future<ProcessResult> Function(
  String command,
  List<String> args,
);

/// Over-the-air updates for the Mac app. The release carries the app as a
/// zip (`Idris-macOS-x86_64.zip`, made with `ditto`, beside the .dmg for
/// first installs). Installing is unzipping it beside the running app and
/// swapping the two bundles by renaming, so a failed update leaves the
/// Idris that was there. The replaced one is moved aside, not deleted, as
/// it's still running; the next launch removes it ([tidy]).
///
/// As with the AppImage, there's no signature to check (the app is signed
/// ad hoc, not by a developer ID): the download comes over HTTPS from
/// GitHub, and its size and SHA-256 must match update.json.
class MacUpdatePlatform implements UpdatePlatform {
  MacUpdatePlatform(this.app, {RunCommand? run}) : _run = run ?? Process.run;

  /// The running app bundle (`…/Idris.app`).
  final String app;
  final RunCommand _run;

  String get _old => p.join(p.dirname(app), '.${p.basename(app)}.old');
  String get _staging => p.join(p.dirname(app), '.Idris-update');

  /// The app this Mac runs, or null when it can't replace itself: a
  /// development build, or the app opened straight from the disk image or
  /// from Downloads with the quarantine flag (macOS then runs a read-only
  /// copy of it, "translocated").
  static MacUpdatePlatform? running() {
    if (!kReleaseMode) return null;
    final bundle = bundleOf(Platform.resolvedExecutable);
    if (bundle == null || !installable(bundle)) return null;
    return MacUpdatePlatform(bundle);
  }

  /// The `.app` a program at [executable] (`X.app/Contents/MacOS/X`) is in.
  static String? bundleOf(String executable) {
    final bundle = p.dirname(p.dirname(p.dirname(executable)));
    return bundle.endsWith('.app') ? bundle : null;
  }

  /// Whether the app at [bundle] is where an update can replace it.
  static bool installable(String bundle) =>
      !bundle.startsWith('/Volumes/') &&
      !bundle.contains('/AppTranslocation/') &&
      !bundle.contains('/Build/Products/');

  final _results = StreamController<InstallResult>.broadcast();

  @override
  Stream<InstallResult> get results => _results.stream;

  @override
  bool get restartsToFinish => true;

  @override
  Future<Installed> info() async => const Installed(
    versionCode: kAppBuild,
    versionName: kAppVersion,
    abi: 'macos-x86_64',
    canInstall: true,
  );

  /// The update is a zip; its version isn't readable from outside, so it's
  /// 0 (the Updater then trusts update.json's).
  @override
  Future<ApkCheck> check(String path) async {
    final f = File(path);
    final head = f.existsSync() ? await f.openRead(0, 4).first : <int>[];
    final zip =
        head.length == 4 &&
        head[0] == 0x50 &&
        head[1] == 0x4b &&
        head[2] == 0x03 &&
        head[3] == 0x04;
    return ApkCheck(valid: zip, package: 'com.isg32.idris', sameSigner: true);
  }

  @override
  Future<void> openInstallSettings() async {}

  @override
  Future<void> install(String path) async {
    final staging = Directory(_staging);
    var movedAside = false;
    try {
      if (staging.existsSync()) await staging.delete(recursive: true);
      await staging.create();
      await _ok('ditto', ['-x', '-k', path, staging.path]);
      final next = staging.listSync().whereType<Directory>().firstWhere(
        (d) => d.path.endsWith('.app'),
        orElse: () => throw StateError('No app in the update'),
      );
      // Not downloaded by a browser, so it has no quarantine flag; cleared
      // anyway, so Gatekeeper never stops the new Idris.
      await _run('xattr', ['-dr', 'com.apple.quarantine', next.path]);
      if (Directory(_old).existsSync()) {
        await Directory(_old).delete(recursive: true);
      }
      await Directory(app).rename(_old);
      movedAside = true;
      await next.rename(app);
      movedAside = false;
      await staging.delete(recursive: true);
      await File(path).delete();
      _results.add(const InstallResult(InstallResult.success));
    } on Object catch (e) {
      // Put the running Idris back where it was.
      if (movedAside && !Directory(app).existsSync()) {
        await Directory(_old).rename(app);
      }
      if (staging.existsSync()) await staging.delete(recursive: true);
      _results.add(InstallResult(1, '$e'));
    }
  }

  Future<void> _ok(String command, List<String> args) async {
    final r = await _run(command, args);
    if (r.exitCode != 0) throw StateError('$command: ${r.stderr}');
  }

  @override
  Future<void> restart() async {
    // -n: a new Idris, while this one (the same app to macOS) quits.
    await _run('open', ['-n', app]);
    exit(0);
  }

  /// Removes what an update left: the Idris it replaced, and a half-done
  /// unzip.
  Future<void> tidy() async {
    for (final d in [_old, _staging]) {
      try {
        final dir = Directory(d);
        if (dir.existsSync()) await dir.delete(recursive: true);
      } on Object catch (e) {
        debugPrint('Couldn\'t remove $d: $e');
      }
    }
  }
}

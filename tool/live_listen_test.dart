// Live check of Rewind's listening time, with the real player (libmpv) and
// audio handler (not part of `flutter test`; run by hand, Linux, ~80 s):
//   flutter test tool/live_listen_test.dart --dart-define=MUSIC=<folder>
// It plays the folder's first song 35 s, pauses 20 s, plays 5 s more, skips
// to the second for 10 s and stops: one listen of about 40 s, none for the
// skip. Its library is in memory; nothing of the app's is touched.
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idris/data/db/database.dart';
import 'package:idris/data/library.dart';
import 'package:idris/platform/audio_handler.dart';
import 'package:idris/platform/cache_manager.dart';
import 'package:idris/platform/local_music.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';

void main() {
  const folder = String.fromEnvironment('MUSIC');

  test('a listen is the time heard, and a skip isn\'t one', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    JustAudioMediaKit.ensureInitialized(linux: true);
    final db = AppDatabase(NativeDatabase.memory());
    final library = Library(db);
    final music = LocalMusic(library, DiskLocalMusic());
    final tmp = Directory.systemTemp.createTempSync('idris_live_');
    final handler = IdrisAudioHandler(
      library: library,
      cache: CacheManager(
        library,
        dir: tmp,
        connectivity: const Stream.empty(),
        checkConnectivity: () async => const [],
        local: music,
      ),
    );
    Future<void> wait(int s) => Future<void>.delayed(Duration(seconds: s));
    Future<List<Listen>> listens() => db.select(db.listens).get();

    await music.scan(folder);
    final tracks = await music.watchTracks().first;
    expect(tracks.length, greaterThanOrEqualTo(2), reason: 'two songs needed');

    await handler.startSession(tracks.take(2).toList(), source: 'live');
    await wait(35);
    await handler.pause();
    await wait(20);
    await handler.play();
    await wait(5);
    await handler.skipToNext();
    await wait(10);
    await handler.stop();
    await wait(1);

    final rows = await listens();
    // ignore: avoid_print
    print([
      for (final l in rows) '${l.title}: ${l.msListened} ms (${l.artist})',
    ]);
    expect(rows, hasLength(1));
    expect(rows.single.videoId, tracks.first.videoId);
    expect(rows.single.msListened, inInclusiveRange(36000, 42000));
    await handler.player.dispose();
    await db.close();
    tmp.deleteSync(recursive: true);
  }, timeout: const Timeout(Duration(minutes: 3)));
}

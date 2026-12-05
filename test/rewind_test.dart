import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:idris/data/db/database.dart';
import 'package:idris/data/library.dart';
import 'package:idris/data/providers.dart';
import 'package:idris/data/rewind.dart';

Track track(String id, {String artist = 'The Marías - Topic'}) => Track(
  videoId: id,
  title: 'Song $id',
  channel: artist,
  durationMs: 200000,
  pinned: false,
);

void main() {
  late AppDatabase db;
  late Library library;
  late Rewind rewind;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    library = Library(db);
    rewind = Rewind(db);
  });
  tearDown(() => db.close());

  Future<void> listen(Track t, DateTime at, int seconds) =>
      library.addListen(t, at, Duration(seconds: seconds));

  group('the 11:11 window', () {
    test('opens at 11:11 and closes at 11:15, morning and evening', () {
      bool open(int h, int m, [int s = 0]) =>
          rewindOpenAt(DateTime(2026, 12, 4, h, m, s));
      expect(open(11, 10, 59), isFalse);
      expect(open(11, 11), isTrue);
      expect(open(11, 14, 59), isTrue);
      expect(open(11, 15), isFalse);
      expect(open(23, 11), isTrue);
      expect(open(23, 15), isFalse);
      expect(open(12, 12), isFalse);
    });

    test('knows when it next changes', () {
      expect(
        rewindNextChange(DateTime(2026, 12, 4, 9)),
        DateTime(2026, 12, 4, 11, 11),
      );
      expect(
        rewindNextChange(DateTime(2026, 12, 4, 11, 12)),
        DateTime(2026, 12, 4, 11, 15),
      );
      expect(
        rewindNextChange(DateTime(2026, 12, 4, 11, 15)),
        DateTime(2026, 12, 4, 23, 11),
      );
      expect(
        rewindNextChange(DateTime(2026, 12, 4, 23, 30)),
        DateTime(2026, 12, 5, 11, 11),
      );
    });
  });

  test('periods begin on Monday, the 1st, and 1 January', () {
    final fri = DateTime(2026, 12, 4, 15);
    expect(RewindPeriod.week.start(fri), DateTime(2026, 11, 30));
    expect(RewindPeriod.week.previousStart(fri), DateTime(2026, 11, 23));
    expect(RewindPeriod.month.start(fri), DateTime(2026, 12));
    expect(RewindPeriod.month.previousStart(fri), DateTime(2026, 11));
    expect(RewindPeriod.year.start(fri), DateTime(2026));
    expect(RewindPeriod.all.start(fri), isNull);
  });

  test('adds up a month: time, plays, the top lists and the hours', () async {
    final now = DateTime(2026, 12, 4, 23);
    await listen(track('a'), DateTime(2026, 12, 1, 21), 200);
    await listen(track('a'), DateTime(2026, 12, 2, 21, 30), 200);
    await listen(track('b'), DateTime(2026, 12, 3, 9), 100);
    await listen(
      track('c', artist: 'Tame Impala'),
      DateTime(2026, 12, 4, 21),
      60,
    );
    // Last month: only in the comparison.
    await listen(
      track('c', artist: 'Tame Impala'),
      DateTime(2026, 11, 20),
      600,
    );

    final s = await rewind.stats(RewindPeriod.month, now: now);
    expect(s.plays, 4);
    expect(s.tracks, 3);
    expect(s.heard, const Duration(seconds: 560));
    expect(s.previousHeard, const Duration(seconds: 600));
    expect(s.topTracks.map((t) => t.videoId), ['a', 'b', 'c']);
    expect(s.topTracks.first.plays, 2);
    // " - Topic" goes, and artists rank by time heard.
    expect(s.topArtists.map((a) => a.name), ['The Marías', 'Tame Impala']);
    expect(s.topArtists.first.heard, const Duration(seconds: 500));
    expect(s.playsByHour[21], 3);
    expect(s.topHour, 21);
    expect(s.streak, 4);
    expect(s.bestStreak, 4);
  });

  test('a streak survives a day with nothing yet, not two', () async {
    await listen(track('a'), DateTime(2026, 12, 2, 10), 60);
    await listen(track('a'), DateTime(2026, 12, 3, 10), 60);
    final today = await rewind.stats(
      RewindPeriod.all,
      now: DateTime(2026, 12, 4, 8),
    );
    expect(today.streak, 2);
    final later = await rewind.stats(
      RewindPeriod.all,
      now: DateTime(2026, 12, 5, 8),
    );
    expect(later.streak, 0);
    expect(later.bestStreak, 2);
  });

  test('history outlives the playlist it came from', () async {
    await listen(track('gone'), DateTime(2026, 12, 1), 120);
    await library.dropOrphans(); // there's no track row for it
    final s = await rewind.stats(RewindPeriod.all, now: DateTime(2026, 12, 4));
    expect(s.topTracks.single.title, 'Song gone');
  });

  test('stats update as listening goes on', () async {
    final now = DateTime(2026, 12, 4, 12);
    final seen = <int>[];
    final sub = rewind
        .watch(RewindPeriod.week, now: () => now)
        .listen((s) => seen.add(s.heard.inSeconds));
    await pumpEventQueue();
    final id = await library.addListen(
      track('a'),
      now,
      const Duration(seconds: 30),
    );
    await pumpEventQueue();
    await library.setListened(id, const Duration(seconds: 90));
    await pumpEventQueue();
    await sub.cancel();
    expect(seen, [0, 30, 90]);
  });

  group('backup', () {
    test(
      'an export carries the history, and importing merges it once',
      () async {
        await listen(track('a'), DateTime(2026, 12, 1, 21), 200);
        await listen(track('b'), DateTime(2026, 12, 2, 9), 100);
        final json = await library.exportJson();

        final other = AppDatabase(NativeDatabase.memory());
        addTearDown(other.close);
        final there = Library(other);
        await there.addListen(
          track('z'),
          DateTime(2026, 1, 1),
          const Duration(minutes: 3),
        );
        final rows = Library.parseListens(json, now: DateTime(2026, 12, 4));
        expect(rows, hasLength(2));
        expect(await there.importListens(rows), 2);
        expect(await there.importListens(rows), 0); // twice counts once
        expect((await there.listenSpan()).count, 3);
        final s = await Rewind(other)
            .stats(RewindPeriod.all, now: DateTime(2026, 12, 4));
        expect(s.topTracks.map((t) => t.title), contains('Song a'));
        expect(s.heard, const Duration(seconds: 480));
      },
    );

    test('without history, an export has no listens', () async {
      await listen(track('a'), DateTime(2026, 12, 1), 200);
      final data = jsonDecode(await library.exportJson(history: false)) as Map;
      expect(data.containsKey('listens'), isFalse);
      expect(data['version'], 2);
    });

    test('a version 1 file still imports, with no history', () {
      const v1 =
          '{"app":"idris","version":1,"playlists":'
          '[{"id":"PLx","title":"X","pinned":true}],"pinnedTracks":[]}';
      expect(Library.parseExport(v1).single.id, 'PLx');
      expect(Library.parseListens(v1), isEmpty);
    });

    test('rows that make no sense are left out, not the file', () {
      final now = DateTime(2026, 12, 4);
      final ok = DateTime(2026, 12, 1).millisecondsSinceEpoch;
      final json = jsonEncode({
        'app': 'idris',
        'version': 2,
        'listens': {
          'fields': Library.listenFields,
          'rows': [
            ['a', ok, 330, 60000, 'Fine', 'X', 200000],
            ['b', 'yesterday', 0, 1, '', '', 0], // not a time
            ['', ok, 0, 1, '', '', 0], // no track
            ['c', DateTime(2030).millisecondsSinceEpoch, 0, 1, '', '', 0],
            ['d', ok, 99999, 999999999, 'x' * 1000, 7, 200000],
            'not a row',
          ],
        },
      });
      final rows = Library.parseListens(json, now: now);
      expect(rows.map((r) => r.videoId.value), ['a', 'd']);
      final d = rows.last;
      expect(d.tzOffsetMin.value, 0); // off the clock face
      expect(d.msListened.value, isNull); // longer than the track
      expect(d.title.value, hasLength(300));
      expect(d.artist.value, '');
      expect(
        () => Library.parseListens('{"app":"other"}'),
        throwsFormatException,
      );
    });
  });

  test('upgrading keeps the plays counted before, untimed', () async {
    final dir = Directory.systemTemp.createTempSync('idris_v3_');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/idris.sqlite');

    // A database as version 3 left it: plays, no listens.
    final v3 = AppDatabase(NativeDatabase(file));
    await Library(v3).addListen(track('x'), DateTime(2026), Duration.zero);
    await v3.customStatement('DROP TABLE listens');
    await v3.customStatement(
      'CREATE TABLE plays (id INTEGER PRIMARY KEY AUTOINCREMENT, '
      'video_id TEXT NOT NULL, played_at INTEGER NOT NULL)',
    );
    await v3.customStatement(
      'INSERT INTO tracks (video_id, title, channel, duration_ms, pinned) '
      "VALUES ('a', 'Sienna', 'The Marías', 180000, 0)",
    );
    final at = DateTime(2026, 11, 1, 21).millisecondsSinceEpoch ~/ 1000;
    await v3.customStatement(
      "INSERT INTO plays (video_id, played_at) VALUES ('a', $at), "
      "('a', ${at + 600}), ('gone', $at)",
    );
    await v3.customStatement('PRAGMA user_version = 3');
    await v3.close();

    final v4 = AppDatabase(NativeDatabase(file));
    addTearDown(v4.close);
    final s = await Rewind(v4)
        .stats(RewindPeriod.all, now: DateTime(2026, 12, 4));
    expect(s.plays, 3);
    expect(s.untimedPlays, 3);
    expect(s.heard, Duration.zero);
    expect(s.topTracks.single.title, 'Sienna'); // 'gone' has no name
    expect(
      await v4
          .customSelect("SELECT name FROM sqlite_master WHERE name = 'plays'")
          .get(),
      isEmpty,
    );
  });

  test('Rewind reads afresh each time it opens', () async {
    final c = ProviderContainer(
      overrides: [libraryProvider.overrideWithValue(library)],
    );
    addTearDown(c.dispose);
    Future<int> open() async {
      final sub = c.listen(rewindProvider(RewindPeriod.all), (_, _) {});
      final s = await c.read(rewindProvider(RewindPeriod.all).future);
      sub.close();
      await Future<void>.delayed(Duration.zero);
      return s.plays;
    }

    expect(await open(), 0);
    await listen(track('a'), DateTime.now(), 40);
    expect(await open(), 1);
  });
}

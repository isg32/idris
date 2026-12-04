import 'package:flutter_test/flutter_test.dart';
import 'package:idris/data/db/database.dart';
import 'package:idris/platform/listen_tracker.dart';

Track track(String id, {int ms = 240000}) => Track(
  videoId: id,
  title: 'T $id',
  channel: 'C',
  durationMs: ms,
  pinned: false,
);

void main() {
  late DateTime now;
  late List<String> log;
  late Map<int, Duration> saved;
  late ListenTracker t;

  void wait(int seconds) => now = now.add(Duration(seconds: seconds));

  setUp(() {
    now = DateTime(2026, 12, 4, 21);
    log = [];
    saved = {};
    var next = 0;
    t = ListenTracker(
      clock: () => now,
      add: (track, at, heard) async {
        log.add('add ${track.videoId} ${heard.inSeconds}');
        saved[++next] = heard;
        return next;
      },
      update: (id, heard) async {
        log.add('update $id ${heard.inSeconds}');
        saved[id] = heard;
      },
    );
  });

  test('a skip before 30 seconds isn\'t counted', () async {
    t
      ..begin(track('a'))
      ..audible(true);
    wait(12);
    t.begin(track('b'));
    await t.idle;
    expect(log, isEmpty);
  });

  test('a listen is saved once it counts, then grows', () async {
    t
      ..begin(track('a'))
      ..audible(true);
    wait(20);
    t.flush();
    wait(15);
    t.flush();
    wait(10);
    t.flush();
    await t.idle;
    expect(log, ['add a 35', 'update 1 45']);
  });

  test(
    'only time with sound counts: loading, pauses and seeks don\'t',
    () async {
      t.begin(track('a'));
      wait(5); // loading
      t.audible(true);
      wait(20);
      t.audible(false); // paused
      wait(600);
      t.audible(true);
      wait(15);
      // A seek moves the position, not the clock: nothing changes.
      t.end();
      await t.idle;
      expect(saved[1], const Duration(seconds: 35));
    },
  );

  test('a long pause writes nothing', () async {
    t
      ..begin(track('a'))
      ..audible(true);
    wait(40);
    t.audible(false);
    for (var i = 0; i < 6; i++) {
      wait(10);
      t.flush();
    }
    await t.idle;
    expect(log, ['add a 40']);
  });

  test('a short track counts after half of it', () async {
    t
      ..begin(track('a', ms: 40000))
      ..audible(true);
    wait(21);
    t.end();
    await t.idle;
    expect(log, ['add a 21']);
  });

  test('the length the player finds decides for an unknown one', () async {
    t
      ..begin(track('a', ms: 0))
      ..lengthIs(const Duration(seconds: 20))
      ..audible(true);
    wait(11);
    t.end();
    await t.idle;
    expect(log, ['add a 11']);
  });

  test('a replay is a new listen', () async {
    t
      ..begin(track('a'))
      ..audible(true);
    wait(240);
    t.begin(track('a'));
    wait(40);
    t.end();
    await t.idle;
    expect(log, ['add a 240', 'add a 40']);
  });

  test('a failed save is let go, and later ones still run', () async {
    var fail = true;
    final t = ListenTracker(
      clock: () => now,
      add: (track, at, heard) async {
        if (fail) throw StateError('disk full');
        log.add('add ${track.videoId}');
        return 1;
      },
      update: (id, heard) async {},
    );
    t
      ..begin(track('a'))
      ..audible(true);
    wait(31);
    t.flush();
    await t.idle;
    fail = false;
    wait(5);
    t.flush();
    await t.idle;
    expect(log, ['add a']);
  });
}

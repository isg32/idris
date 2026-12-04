import 'package:drift/drift.dart';

import 'db/database.dart';

/// The stretch of time Rewind looks back over. Each is the calendar one
/// you're in (this week from Monday, this month, this year), so it grows
/// as you listen and starts again with the next.
enum RewindPeriod {
  week('Week'),
  month('Month'),
  year('Year'),
  all('All time');

  const RewindPeriod(this.label);
  final String label;

  /// When this period began, in local time; null for all time.
  DateTime? start(DateTime now) => switch (this) {
    week => DateTime(now.year, now.month, now.day - (now.weekday - 1)),
    month => DateTime(now.year, now.month),
    year => DateTime(now.year),
    all => null,
  };

  /// When the one before began (it ends where this one starts).
  DateTime? previousStart(DateTime now) => switch (this) {
    week => DateTime(now.year, now.month, now.day - (now.weekday - 1) - 7),
    month => DateTime(now.year, now.month - 1),
    year => DateTime(now.year - 1),
    all => null,
  };
}

/// Rewind opens from 11:11 to 11:15, morning and evening: make a wish,
/// look back. Listening is counted all day; only the way in is timed.
bool rewindOpenAt(DateTime t) =>
    (t.hour == 11 || t.hour == 23) && t.minute >= 11 && t.minute < 15;

/// When Rewind next opens or closes after [t].
DateTime rewindNextChange(DateTime t) {
  if (rewindOpenAt(t)) return DateTime(t.year, t.month, t.day, t.hour, 15);
  for (final h in [11, 23, 35]) {
    final at = DateTime(t.year, t.month, t.day, h, 11);
    if (at.isAfter(t)) return at;
  }
  return DateTime(t.year, t.month, t.day + 1, 11, 11); // not reached
}

/// Whether Rewind is open: now, then at every change. The clock is read
/// again every [every] rather than waited on for hours, since a sleeping
/// phone holds timers back and the clock can be changed by hand.
Stream<bool> watchRewindOpen({
  DateTime Function() now = DateTime.now,
  Duration every = const Duration(seconds: 15),
}) async* {
  bool? last;
  while (true) {
    final t = now();
    final open = rewindOpenAt(t);
    if (open != last) yield last = open;
    // A moment past the change, so the check after it sees it.
    final change =
        rewindNextChange(t).difference(t) + const Duration(milliseconds: 50);
    await Future<void>.delayed(change < every ? change : every);
  }
}

class RewindTrack {
  const RewindTrack({
    required this.videoId,
    required this.title,
    required this.artist,
    required this.plays,
    required this.heard,
  });

  final String videoId;
  final String title;
  final String artist;
  final int plays;
  final Duration heard;
}

class RewindArtist {
  const RewindArtist({
    required this.name,
    required this.plays,
    required this.heard,
  });

  final String name;
  final int plays;
  final Duration heard;
}

/// What a period of listening adds up to.
class RewindStats {
  const RewindStats({
    required this.period,
    required this.from,
    required this.heard,
    required this.plays,
    required this.tracks,
    required this.untimedPlays,
    required this.topTracks,
    required this.topArtists,
    required this.playsByHour,
    required this.streak,
    required this.bestStreak,
    required this.previousHeard,
    required this.first,
  });

  final RewindPeriod period;

  /// When the period began (null: all time).
  final DateTime? from;

  /// Time heard. Plays from before Rewind have none (see [untimedPlays]).
  final Duration heard;
  final int plays;

  /// Different tracks played.
  final int tracks;

  /// Plays counted before listening time was, so in [plays] but not in
  /// [heard].
  final int untimedPlays;

  /// The five most played, most first.
  final List<RewindTrack> topTracks;

  /// The five most heard, most first.
  final List<RewindArtist> topArtists;

  /// Plays in each hour of the day (local time where they were played),
  /// 0 to 23.
  final List<int> playsByHour;

  /// Days in a row with a listen, up to today (or yesterday, when today
  /// has none yet); 0 when neither has one.
  final int streak;

  /// The most days in a row within the period.
  final int bestStreak;

  /// Time heard in the period before (null: all time).
  final Duration? previousHeard;

  /// The first listen in the period.
  final DateTime? first;

  bool get isEmpty => plays == 0;

  /// The hour most plays start in, if any.
  int? get topHour {
    var best = -1, most = 0;
    for (var h = 0; h < 24; h++) {
      if (playsByHour[h] > most) (best, most) = (h, playsByHour[h]);
    }
    return best < 0 ? null : best;
  }
}

/// Rewind's numbers, from the listens (`Listens`). Each is worked out from
/// the rows when asked, with nothing kept that could drift from them.
class Rewind {
  Rewind(this.db);

  final AppDatabase db;

  /// [period]'s stats, again whenever a listen is added or grows.
  Stream<RewindStats> watch(
    RewindPeriod period, {
    DateTime Function() now = DateTime.now,
  }) => db
      .customSelect('SELECT 1', readsFrom: {db.listens})
      .watch()
      .asyncMap((_) => stats(period, now: now()));

  Future<RewindStats> stats(RewindPeriod period, {DateTime? now}) async {
    final at = now ?? DateTime.now();
    final from = period.start(at);
    final since = from?.millisecondsSinceEpoch ?? 0;
    final v = [Variable.withInt(since)];
    Future<List<QueryRow>> rows(String sql, [List<Variable>? vars]) => db
        .customSelect(sql, variables: vars ?? v, readsFrom: {db.listens})
        .get();

    final total = (await rows(
      'SELECT COUNT(*) AS n, COUNT(DISTINCT video_id) AS t, '
      'COALESCE(SUM(ms_listened), 0) AS ms, '
      'COALESCE(SUM(ms_listened IS NULL), 0) AS untimed, '
      'MIN(started_at) AS first '
      'FROM listens WHERE started_at >= ?',
    )).single;

    // Names from the latest listen that has one (older plays may not).
    final tracks = await rows(
      'SELECT l.video_id, COUNT(*) AS n, COALESCE(SUM(l.ms_listened), 0) AS ms, '
      '  (SELECT x.title FROM listens x WHERE x.video_id = l.video_id '
      "     AND x.title != '' ORDER BY x.started_at DESC LIMIT 1) AS title, "
      '  (SELECT x.artist FROM listens x WHERE x.video_id = l.video_id '
      "     AND x.title != '' ORDER BY x.started_at DESC LIMIT 1) AS artist "
      'FROM listens l WHERE l.started_at >= ? '
      'GROUP BY l.video_id ORDER BY n DESC, ms DESC LIMIT 25',
    );

    final artists = await rows(
      'SELECT artist, COUNT(*) AS n, COALESCE(SUM(ms_listened), 0) AS ms '
      "FROM listens WHERE started_at >= ? AND artist != '' GROUP BY artist",
    );

    final hours = await rows(
      'SELECT ((started_at / 60000 + tz_offset_min) / 60) % 24 AS h, '
      'COUNT(*) AS n FROM listens WHERE started_at >= ? GROUP BY h',
    );

    // Every day with a listen, as days since the epoch where it was played.
    final days = await rows(
      'SELECT DISTINCT (started_at / 60000 + tz_offset_min) / 1440 AS d '
      'FROM listens ORDER BY d',
      const [],
    );

    Duration? previousHeard;
    final prev = period.previousStart(at);
    if (prev != null) {
      final r = (await rows(
        'SELECT COALESCE(SUM(ms_listened), 0) AS ms FROM listens '
        'WHERE started_at >= ? AND started_at < ?',
        [
          Variable.withInt(prev.millisecondsSinceEpoch),
          Variable.withInt(since),
        ],
      )).single;
      previousHeard = Duration(milliseconds: r.read<int>('ms'));
    }

    final byHour = List.filled(24, 0);
    for (final r in hours) {
      byHour[r.read<int>('h')] = r.read<int>('n');
    }

    final streaks = _streaks(
      [for (final r in days) r.read<int>('d')],
      today: _day(at),
      from: from == null ? null : _day(from),
    );
    final first = total.read<int?>('first');
    return RewindStats(
      period: period,
      from: from,
      heard: Duration(milliseconds: total.read<int>('ms')),
      plays: total.read<int>('n'),
      tracks: total.read<int>('t'),
      untimedPlays: total.read<int>('untimed'),
      topTracks: [
        for (final r in tracks)
          if ((r.read<String?>('title') ?? '').isNotEmpty)
            RewindTrack(
              videoId: r.read<String>('video_id'),
              title: r.read<String>('title'),
              artist: artistName(r.read<String?>('artist') ?? ''),
              plays: r.read<int>('n'),
              heard: Duration(milliseconds: r.read<int>('ms')),
            ),
      ].take(5).toList(),
      topArtists: _artists(artists),
      playsByHour: byHour,
      streak: streaks.streak,
      bestStreak: streaks.bestStreak,
      previousHeard: previousHeard,
      first: first == null ? null : DateTime.fromMillisecondsSinceEpoch(first),
    );
  }

  /// "The Marías - Topic" (YouTube Music's channel for an artist) is The
  /// Marías.
  static String artistName(String channel) {
    const topic = ' - Topic';
    return channel.endsWith(topic)
        ? channel.substring(0, channel.length - topic.length)
        : channel;
  }

  static List<RewindArtist> _artists(List<QueryRow> rows) {
    final plays = <String, int>{}, ms = <String, int>{};
    for (final r in rows) {
      final name = artistName(r.read<String>('artist'));
      plays[name] = (plays[name] ?? 0) + r.read<int>('n');
      ms[name] = (ms[name] ?? 0) + r.read<int>('ms');
    }
    final names = plays.keys.toList()
      ..sort((a, b) {
        final byTime = ms[b]!.compareTo(ms[a]!);
        return byTime != 0 ? byTime : plays[b]!.compareTo(plays[a]!);
      });
    return [
      for (final n in names.take(5))
        RewindArtist(
          name: n,
          plays: plays[n]!,
          heard: Duration(milliseconds: ms[n]!),
        ),
    ];
  }

  /// [t]'s day, counted as the listens' days are.
  static int _day(DateTime t) =>
      (t.millisecondsSinceEpoch ~/ 60000 + t.timeZoneOffset.inMinutes) ~/ 1440;

  /// The streak up to [today], and the longest run of days on or after
  /// [from], from the sorted [days].
  static ({int streak, int bestStreak}) _streaks(
    List<int> days, {
    required int today,
    required int? from,
  }) {
    final have = days.toSet();
    var end = have.contains(today) ? today : today - 1;
    var streak = 0;
    while (have.contains(end)) {
      streak++;
      end--;
    }
    var best = 0, run = 0, last = -2;
    for (final d in days) {
      if (from != null && d < from) continue;
      run = d == last + 1 ? run + 1 : 1;
      last = d;
      if (run > best) best = run;
    }
    return (streak: streak, bestStreak: best);
  }
}

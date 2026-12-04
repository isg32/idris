import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/db/database.dart';

/// Saves a listen: [track] started at [startedAt], heard for [heard] so far;
/// returns its row.
typedef AddListen = Future<int> Function(
  Track track,
  DateTime startedAt,
  Duration heard,
);

/// Saves how long listen [id] has been heard.
typedef SetListened = Future<void> Function(int id, Duration heard);

/// How long a track must be heard to count (for Recently played and
/// Rewind): 30 seconds, or half of a track shorter than a minute. A skip
/// doesn't count.
Duration countsAfter(int durationMs) => durationMs > 0 && durationMs < 60000
    ? Duration(milliseconds: durationMs ~/ 2)
    : const Duration(seconds: 30);

/// Measures how long each track is actually heard: the time the player is
/// playing with sound coming out (not loading, buffering or paused), by the
/// clock, so seeking neither adds nor takes away.
///
/// A listen is saved once it [countsAfter], and its time is saved again at
/// every [flush] (the audio handler flushes every few seconds), on pause
/// and when it ends, so a crash or a killed app loses a few seconds at
/// most. Writes run one after another, in order.
class ListenTracker {
  ListenTracker({
    required this.add,
    required this.update,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AddListen add;
  final SetListened update;
  final DateTime Function() _clock;

  _Listen? _now;
  bool _audible = false;
  Future<void> _writes = Future.value();

  /// Whether a listen is going on (a track began and hasn't ended).
  bool get listening => _now != null;

  /// [track] starts from the beginning: a new listen; the one before ends.
  void begin(Track track) {
    end();
    _now = _Listen(track, _clock());
  }

  /// The track's length, once the player knows it (the library may not).
  void lengthIs(Duration length) {
    final l = _now;
    if (l == null || length <= Duration.zero) return;
    l.track = l.track.copyWith(durationMs: length.inMilliseconds);
  }

  /// Sound is coming out ([on]) or has stopped (paused, buffering, ended).
  void audible(bool on) {
    if (on == _audible) return;
    _bank();
    _audible = on;
    if (!on) flush();
  }

  /// Saves the listen so far, if it counts yet.
  void flush() {
    final l = _now;
    if (l == null) return;
    _bank();
    final heard = l.heard;
    if (l.id == null && heard < countsAfter(l.track.durationMs)) return;
    // Nothing new (paused): no write, so a long pause costs nothing.
    if (heard == l.saved) return;
    l.saved = heard;
    final track = l.track;
    _writes = _writes.then((_) async {
      try {
        final id = l.id;
        if (id == null) {
          l.id = await add(track, l.startedAt, heard);
        } else {
          await update(id, heard);
        }
      } on Object catch (e) {
        debugPrint('Listen of ${track.videoId} not saved: $e');
      }
    });
  }

  /// The listen ends (another track, or the session stopped).
  void end() {
    flush();
    _now = null;
  }

  /// Done when every save so far is (for tests).
  Future<void> get idle => _writes;

  /// Adds the audible time since the last call to the listen.
  void _bank() {
    final now = _clock();
    final l = _now;
    if (l != null && _audible && l.since != null) {
      l.heard += now.difference(l.since!);
    }
    if (l != null) l.since = now;
  }
}

class _Listen {
  _Listen(this.track, this.startedAt) : since = startedAt;

  Track track;
  final DateTime startedAt;
  Duration heard = Duration.zero;
  DateTime? since;

  /// Its row, once saved.
  int? id;

  /// The time last sent to be saved.
  Duration? saved;
}

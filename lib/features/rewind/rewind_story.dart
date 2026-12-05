import 'dart:async';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/icons/v_icons.dart';
import '../../core/theme/v_colors.dart';
import '../../core/theme/v_text.dart';
import '../../core/theme/v_tokens.dart';
import '../../core/widgets/v_buttons.dart';
import '../../core/widgets/v_ink.dart';
import '../../data/providers.dart';
import '../../data/rewind.dart';
import '../common.dart';
import 'rewind_generating.dart';
import 'rewind_page.dart';

/// Rewind as stories, one card at a time, as Wrapped does: the minutes,
/// the #1 track, the top artist, your hour, then the share card. Tap the
/// right of the screen for the next card, the left for the one before.
class RewindStory extends ConsumerStatefulWidget {
  const RewindStory({super.key});

  @override
  ConsumerState<RewindStory> createState() => _RewindStoryState();
}

class _RewindStoryState extends ConsumerState<RewindStory> {
  int _i = 0;
  final _card = GlobalKey();
  bool _saving = false;
  String? _said;

  void _go(int by, int count) {
    final next = _i + by;
    if (next >= count) {
      _close();
      return;
    }
    setState(() {
      _i = next.clamp(0, count - 1);
      _said = null;
    });
  }

  void _close() => context.canPop() ? context.pop() : context.go(Routes.rewind);

  /// The share card as a 1080 × 1920 picture, saved where the user picks.
  Future<void> _save(RewindStats s) async {
    if (_saving) return;
    setState(() => _saving = true);
    String said;
    try {
      final boundary =
          _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(
        pixelRatio: 1080 / boundary.size.width,
      );
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      final path = await FilePicker.saveFile(
        dialogTitle: 'Save your Rewind',
        fileName: 'idris-rewind-${s.period.name}.png',
        mimeType: 'image/png',
        bytes: png!.buffer.asUint8List(),
      );
      said = path == null ? '' : 'Saved.';
    } on Object catch (e) {
      debugPrint('Saving the Rewind card failed: $e');
      said = 'Couldn\'t save the picture.';
    }
    if (mounted) {
      setState(() {
        _saving = false;
        _said = said.isEmpty ? null : said;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final period = ref.watch(rewindPeriodProvider);
    final intro = ref.watch(rewindIntroProvider).hasValue;
    final s = intro ? ref.watch(rewindProvider(period)).value : null;
    if (s == null) {
      return const CupertinoPageScaffold(
        backgroundColor: VColors.black,
        child: VInkScope(
          ink: VColors.white,
          child: Center(child: RewindGenerating()),
        ),
      );
    }
    if (s.isEmpty) {
      return CupertinoPageScaffold(
        backgroundColor: VColors.black,
        child: VInkScope(
          ink: VColors.white,
          child: GestureDetector(
            onTap: _close,
            child: Center(
              child: Text(
                'Nothing played in this stretch yet.',
                style: VText.body,
              ),
            ),
          ),
        ),
      );
    }

    // Each card, and whether it's the other way round (black on white).
    final cards = <(bool, Widget Function())>[
      (false, () => _Minutes(s)),
      if (s.topTracks.isNotEmpty) (false, () => _TopTrack(s)),
      if (s.topArtists.isNotEmpty) (true, () => _TopArtist(s)),
      if (s.topHour != null) (false, () => _Hour(s)),
      (
        false,
        () => _Share(
          s,
          cardKey: _card,
          saving: _saving,
          said: _said,
          onSave: () => unawaited(_save(s)),
        ),
      ),
    ];
    final i = _i.clamp(0, cards.length - 1);
    final inverted = cards[i].$1;
    final ink = inverted ? VColors.black : VColors.white;
    final last = i == cards.length - 1;

    return CupertinoPageScaffold(
      backgroundColor: VColors.onColor(ink),
      child: VInkScope(
        ink: ink,
        child: DefaultTextStyle.merge(
          style: TextStyle(color: ink),
          child: SafeArea(
            child: Stack(
              children: [
                // Halves of the screen: back and on. The share card's
                // button sits above them.
                Positioned.fill(
                  child: Row(
                    children: [
                      Expanded(
                        flex: 1,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => _go(-1, cards.length),
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: last ? null : () => _go(1, cards.length),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          for (var k = 0; k < cards.length; k++) ...[
                            if (k > 0) const SizedBox(width: 4),
                            Expanded(
                              child: Container(
                                height: 3,
                                decoration: BoxDecoration(
                                  color: k <= i ? ink : null,
                                  border: k <= i
                                      ? null
                                      : Border.all(color: ink, width: 0.5),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'REWIND · ${_periodName(s).toUpperCase()}',
                              style: VText.eyebrow,
                            ),
                          ),
                          GestureDetector(
                            onTap: _close,
                            child: Semantics(
                              button: true,
                              label: 'Close',
                              child: const SizedBox.square(
                                dimension: 44,
                                child: Align(
                                  alignment: Alignment.centerRight,
                                  child: VIconView(VIcon.close, size: 22),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                      Expanded(
                        child: AnimatedSwitcher(
                          duration: VMotion.standard,
                          switchInCurve: VMotion.curve,
                          child: KeyedSubtree(
                            key: ValueKey(i),
                            child: IgnorePointer(
                              ignoring: !last,
                              child: cards[i].$2(),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "this week", "December", "2026", "all time".
String _periodName(RewindStats s) {
  final at = s.from ?? DateTime.now();
  return switch (s.period) {
    RewindPeriod.week => 'this week',
    RewindPeriod.month => DateFormat('MMMM').format(at),
    RewindPeriod.year => '${at.year}',
    RewindPeriod.all => 'all time',
  };
}

/// A story card: its words centred down the screen.
class _Story extends StatelessWidget {
  const _Story(this.children);
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final (k, w) in children.indexed) ...[
        if (k > 0) const SizedBox(height: 16),
        w,
      ],
    ],
  );
}

class _Minutes extends StatelessWidget {
  const _Minutes(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    final m = s.heard.inMinutes;
    return _Story([
      Text(
        s.period == RewindPeriod.all
            ? 'In Idris, you\'ve listened for'
            : 'In ${_periodName(s)}, you\'ve listened for',
        style: VText.inter(16, weight: 500),
      ),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text(
          VFormat.listened(s.heard),
          style: VText.doto(112, weight: 900, height: 0.95),
        ),
      ),
      Text(m == 1 ? 'minute.' : 'minutes.', style: VText.inter(24)),
      Text(
        '${VFormat.hm(s.heard)} across ${VFormat.count(s.plays, 'play')} of '
        '${VFormat.count(s.tracks, 'track')}. It goes up every time you '
        'press play.',
        style: VText.inter(14, weight: 300, height: 1.5),
      ),
    ]);
  }
}

class _TopTrack extends StatelessWidget {
  const _TopTrack(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    final t = s.topTracks.first;
    return LayoutBuilder(
      builder: (context, c) {
        final side = (c.maxWidth).clamp(0, c.maxHeight * 0.5).toDouble();
        return _Story([
          Text('YOUR #1 TRACK', style: VText.eyebrow),
          TrackArt(t.videoId, size: side, radius: VRadius.cardLarge),
          Text(
            t.title,
            style: VText.inter(28, height: 1.15),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
          Text(
            [
              if (t.artist.isNotEmpty) t.artist,
              VFormat.count(t.plays, 'play'),
              if (t.heard > Duration.zero) VFormat.hm(t.heard),
            ].join(' · '),
            style: VText.inter(14, weight: 300),
          ),
        ]);
      },
    );
  }
}

class _TopArtist extends StatelessWidget {
  const _TopArtist(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    final a = s.topArtists.first;
    final total = s.heard.inMilliseconds;
    final share = total > 0 ? a.heard.inMilliseconds / total : 0.0;
    final next = s.topArtists.elementAtOrNull(1);
    final ink = VInk.of(context);
    return _Story([
      Text('YOUR TOP ARTIST', style: VText.eyebrow),
      Text(a.name, style: VText.doto(56, weight: 900, height: 1)),
      Text(
        [
          if (a.heard > Duration.zero)
            a.heard < const Duration(minutes: 1)
                ? '${a.heard.inSeconds} seconds'
                : '${VFormat.thousands(a.heard.inMinutes)} minutes'
          else
            VFormat.count(a.plays, 'play'),
          if (share > 0) '${(share * 100).round()} % of all you heard',
          if (next != null) 'Next: ${next.name}',
        ].join('. '),
        style: VText.inter(15, weight: 300, height: 1.5),
      ),
      if (share > 0)
        Container(
          height: 14,
          decoration: BoxDecoration(
            border: Border.all(color: ink),
            borderRadius: BorderRadius.circular(VRadius.pill),
          ),
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: share.clamp(0.03, 1),
            child: Container(
              decoration: BoxDecoration(
                color: ink,
                borderRadius: BorderRadius.circular(VRadius.pill),
              ),
            ),
          ),
        ),
    ]);
  }
}

class _Hour extends StatelessWidget {
  const _Hour(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    final h = s.topHour!;
    final late = [for (var x = 0; x < 5; x++) s.playsByHour[x]]
        .fold<int>(0, (a, b) => a + b);
    final ink = VInk.of(context);
    final most = s.playsByHour.fold<int>(1, (a, b) => b > a ? b : a);
    return _Story([
      Text('YOUR HOUR', style: VText.eyebrow),
      Text(
        '${h.toString().padLeft(2, '0')}:00',
        style: VText.doto(112, weight: 900, height: 0.95),
      ),
      Text(
        [
          'Most of your plays start around then',
          if (late > 0) '${VFormat.count(late, 'play')} came after midnight',
        ].join('. '),
        style: VText.inter(15, weight: 300, height: 1.5),
      ),
      SizedBox(
        height: 80,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final n in s.playsByHour)
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: FractionallySizedBox(
                    heightFactor: n == 0 ? 0.04 : 0.08 + 0.92 * n / most,
                    alignment: Alignment.bottomCenter,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: ink,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(3),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ]);
  }
}

/// The last story: the share card, and Save image.
class _Share extends StatelessWidget {
  const _Share(
    this.s, {
    required this.cardKey,
    required this.saving,
    required this.said,
    required this.onSave,
  });

  final RewindStats s;
  final GlobalKey cardKey;
  final bool saving;
  final String? said;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 12),
      Expanded(
        child: Center(
          child: AspectRatio(
            aspectRatio: 9 / 16,
            // Taps go through the picture, to the halves for back.
            child: IgnorePointer(
              child: RepaintBoundary(key: cardKey, child: ShareCard(s)),
            ),
          ),
        ),
      ),
      const SizedBox(height: 16),
      VButton.primary(saving ? 'Saving…' : 'Save image', onPressed: onSave),
      if (said != null) ...[
        const SizedBox(height: 8),
        Text(said!, style: VText.secondary),
      ],
    ],
  );
}

/// Rewind on one card to share, in the shape of Wrapped's: a picture with
/// the period up its side, top artists and songs, minutes and one more
/// number. Drawn at any size (it scales), always black on white or white
/// on black.
class ShareCard extends StatelessWidget {
  const ShareCard(this.s, {super.key, this.light = false});

  final RewindStats s;
  final bool light;

  @override
  Widget build(BuildContext context) {
    final ink = light ? VColors.black : VColors.white;
    final paper = VColors.onColor(ink);
    final big = switch (s.period) {
      RewindPeriod.week => 'WEEK',
      RewindPeriod.month => DateFormat('MMM').format(s.from!).toUpperCase(),
      RewindPeriod.year => '${s.from!.year}',
      RewindPeriod.all => 'ALL',
    };
    final top = s.topTracks.firstOrNull;
    final (statLabel, stat) = s.topHour != null
        ? ('Top Hour', '${s.topHour.toString().padLeft(2, '0')}:00')
        : ('Streak', '${s.bestStreak} days');

    Widget list(String label, List<String> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: VText.inter(10, weight: 300)),
        const SizedBox(height: 4),
        for (final (k, t) in items.take(5).indexed)
          Text(
            '${k + 1}  $t',
            style: VText.inter(12, weight: 600, height: 1.5),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
      ],
    );

    Widget number(String label, String value) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: VText.inter(10, weight: 300)),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(value, style: VText.doto(30, weight: 900, height: 1.1)),
        ),
      ],
    );

    // Laid out at 300 × 533 and scaled to whatever size it's shown or saved.
    return FittedBox(
      child: SizedBox(
        width: 300,
        height: 533,
        child: VInkScope(
          ink: ink,
          child: DefaultTextStyle(
            style: TextStyle(color: ink, fontFamily: VText.interFamily),
            // Filled to the corners, so the saved picture has none
            // see-through (most apps show those white).
            child: Container(
              color: paper,
              padding: const EdgeInsets.all(6),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                decoration: BoxDecoration(
                  color: paper,
                  border: Border.all(color: ink),
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: 250,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: CustomPaint(
                          painter: _Dots(ink),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 66,
                                child: Center(
                                  child: RotatedBox(
                                    quarterTurns: 3,
                                    child: Container(
                                      color: paper,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                      ),
                                      child: Text(
                                        big,
                                        style: VText.doto(
                                          58,
                                          weight: 900,
                                          height: 1,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    4,
                                    16,
                                    14,
                                    16,
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      color: paper,
                                      border: Border.all(color: ink, width: 2),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    clipBehavior: Clip.antiAlias,
                                    child: top == null
                                        ? const SizedBox.expand()
                                        : LayoutBuilder(
                                            builder: (context, c) => TrackArt(
                                              top.videoId,
                                              size: c.biggest.shortestSide,
                                              radius: 0,
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: list('Top Artists', [
                            for (final a in s.topArtists) a.name,
                          ]),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: list('Top Songs', [
                            for (final t in s.topTracks) t.title,
                          ]),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: number(
                            'Minutes Listened',
                            VFormat.listened(s.heard),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: number(statLabel, stat)),
                      ],
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Text('Idris', style: VText.doto(20, weight: 800)),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            'REWIND · ${_periodName(s).toUpperCase()}',
                            style: VText.inter(
                              10,
                              weight: 600,
                              letterSpacing: 1,
                            ),
                            textAlign: TextAlign.end,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A dot-matrix ground, as Idris's Doto type is made of.
class _Dots extends CustomPainter {
  _Dots(this.ink);
  final Color ink;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = ink;
    const step = 12.0;
    for (var y = step / 2; y < size.height; y += step) {
      for (var x = step / 2; x < size.width; x += step) {
        canvas.drawCircle(Offset(x, y), 2.2, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dots old) => old.ink != ink;
}

/// Opens the stories over everything.
void openRewindStory(BuildContext context) =>
    unawaited(context.push(Routes.rewindStory));

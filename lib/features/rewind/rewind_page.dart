import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';
import '../../core/format.dart';
import '../../core/icons/v_icons.dart';
import '../../core/layout.dart';
import '../../core/theme/v_text.dart';
import '../../core/theme/v_tokens.dart';
import '../../core/widgets/v_buttons.dart';
import '../../core/widgets/v_controls.dart';
import '../../core/widgets/v_ink.dart';
import '../../core/widgets/v_list.dart';
import '../../core/widgets/v_page.dart';
import '../../core/widgets/v_surface.dart';
import '../../data/providers.dart';
import '../../data/rewind.dart';
import '../common.dart';
import '../player/mini_player.dart';
import 'rewind_generating.dart';
import 'rewind_story.dart';

/// The period Rewind shows (Month when it opens).
final rewindPeriodProvider = NotifierProvider<_Period, RewindPeriod>(
  _Period.new,
);

class _Period extends Notifier<RewindPeriod> {
  @override
  RewindPeriod build() => RewindPeriod.month;

  void set(RewindPeriod p) => state = p;
}

/// Rewind: your listening, live — minutes, top tracks and artists, the
/// hours you listen, streaks. Opened from Home (or the sidebar) between
/// 11:11 and 11:15; once open, it stays until closed.
/// Time heard: minutes, or the seconds while under one (not "0 min").
String _heard(Duration d) => d < const Duration(minutes: 1)
    ? '${d.inSeconds} s'
    : '${VFormat.thousands(d.inMinutes)} min';

class RewindPage extends ConsumerWidget {
  const RewindPage({super.key, this.from = 'Home'});

  /// Where it was opened from, for the back button on a phone.
  final String from;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final period = ref.watch(rewindPeriodProvider);
    // Nothing until it's worked out and the "Generating" moment has passed.
    final intro = ref.watch(rewindIntroProvider).hasValue;
    final stats = intro ? ref.watch(rewindProvider(period)).value : null;
    final framed = VLayout.of(context).framed;
    final mini = ref.watch(sessionProvider.select((s) => s.active));
    final bottom = MediaQuery.paddingOf(context).bottom;

    final picker = VSegmented<RewindPeriod>(
      segments: {for (final p in RewindPeriod.values) p: p.label},
      value: period,
      onChanged: ref.read(rewindPeriodProvider.notifier).set,
    );
    // Rewind as stories, Wrapped's way, ending on the card to share.
    final story = stats == null || stats.isEmpty
        ? null
        : VCircleButton(
            icon: VIcon.play,
            onTap: () => openRewindStory(context),
          );
    final body = stats == null
        ? const <Widget>[Center(child: RewindGenerating())]
        : stats.isEmpty
        ? [const VFootnote('Nothing played in this stretch yet.')]
        : asideAndMain(
            context,
            aside: [
              _Total(stats),
              _Tiles(stats),
              const SectionHeading('When you listen'),
              _Hours(stats),
              if (stats.topArtists.isNotEmpty) ...[
                const SectionHeading('Top artists'),
                _Artists(stats),
              ],
            ],
            main: [
              const SectionHeading('Top tracks'),
              _TopTracks(stats),
              if (stats.untimedPlays > 0)
                VFootnote(
                  '${VFormat.thousands(stats.untimedPlays)} plays from before '
                  'Rewind count as plays, without minutes: their time '
                  'wasn\'t measured then.',
                ),
              const VFootnote(
                'Counted on this device as you listen. A track counts after '
                '30 seconds. Export library keeps it with your playlists.',
              ),
            ],
          );

    final Widget page = framed
        ? VTabPage(
            title: 'Rewind',
            eyebrow: 'LIVE · UPDATED AS YOU LISTEN',
            trailing: story,
            header: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: picker,
            ),
            children: body,
          )
        : VDetailPage(
            backLabel: from,
            onBack: () =>
                context.canPop() ? context.pop() : context.go(Routes.home),
            title: 'Rewind',
            action: story,
            children: [picker, ...body],
          );
    if (!mini || framed) return page;
    return Stack(
      children: [
        VBottomInset(extra: miniPlayerHeight + 12, child: page),
        Positioned(
          left: 0,
          right: 0,
          bottom: bottom + 12,
          child: const MiniPlayer(dock: 12),
        ),
      ],
    );
  }
}

/// "1,284 minutes", and how that compares with the period before.
class _Total extends StatelessWidget {
  const _Total(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    final minutes = s.heard.inMinutes;
    final before = s.previousHeard?.inMinutes;
    final what = switch (s.period) {
      RewindPeriod.week => 'last week',
      RewindPeriod.month => 'last month',
      RewindPeriod.year => 'last year',
      RewindPeriod.all => '',
    };
    final note = switch (s.period) {
      RewindPeriod.all when s.first != null =>
        'Since ${VFormat.longDate(s.first!)}',
      _ when before == null || before == 0 => 'Nothing to compare with yet',
      _ when minutes >= before =>
        '${VFormat.thousands(minutes - before)} '
            'more than all of $what',
      _ => '${VFormat.thousands(before - minutes)} to go to match $what',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: Text(
                VFormat.listened(s.heard),
                style: VText.doto(72, weight: 900, height: 1),
              ),
            ),
            const SizedBox(width: 10),
            Text(
              minutes == 1 ? 'minute' : 'minutes',
              style: VText.inter(15, weight: 500),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(note, style: VText.secondary),
      ],
    );
  }
}

/// Plays, tracks, streak.
class _Tiles extends StatelessWidget {
  const _Tiles(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    Widget tile(String value, String label) => Expanded(
      child: VCard(
        radius: VRadius.taskRow,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(value, style: VText.doto(24, height: 1)),
            const SizedBox(height: 6),
            Text(label, style: VText.secondary),
          ],
        ),
      ),
    );
    return Row(
      children: [
        tile(VFormat.thousands(s.plays), s.plays == 1 ? 'play' : 'plays'),
        const SizedBox(width: 8),
        tile(VFormat.thousands(s.tracks), s.tracks == 1 ? 'track' : 'tracks'),
        const SizedBox(width: 8),
        s.period == RewindPeriod.week || s.streak > 0
            ? tile('${s.streak}d', 'streak')
            : tile('${s.bestStreak}d', 'best streak'),
      ],
    );
  }
}

/// Plays in each hour of the day, as bars.
class _Hours extends StatelessWidget {
  const _Hours(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    final ink = VInk.of(context);
    final most = s.playsByHour.fold<int>(1, (a, b) => b > a ? b : a);
    final top = s.topHour;
    return Semantics(
      label: top == null ? null : 'You listen most around $top:00',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (top != null)
            Text(
              'MOSTLY AROUND ${top.toString().padLeft(2, '0')}:00',
              style: VText.eyebrow,
            ),
          const SizedBox(height: 10),
          SizedBox(
            height: 88,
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
          const VDivider(),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              for (final h in ['00', '06', '12', '18', '24'])
                Text(h, style: VText.doto(12)),
            ],
          ),
        ],
      ),
    );
  }
}

/// Artists by time heard, with a bar each.
class _Artists extends StatelessWidget {
  const _Artists(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    final ink = VInk.of(context);
    final most = s.topArtists.first;
    double share(RewindArtist a) => most.heard > Duration.zero
        ? a.heard.inMilliseconds / most.heard.inMilliseconds
        : a.plays / most.plays;
    return Column(
      children: [
        for (final a in s.topArtists)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        a.name,
                        style: VText.rowTitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      a.heard > Duration.zero
                          ? _heard(a.heard)
                          : VFormat.count(a.plays, 'play'),
                      style: VText.secondary,
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                VOutlined(
                  radius: VRadius.pill,
                  color: ink,
                  child: SizedBox(
                    height: 8,
                    child: FractionallySizedBox(
                      widthFactor: share(a).clamp(0.02, 1),
                      alignment: Alignment.centerLeft,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: ink,
                          borderRadius: BorderRadius.circular(VRadius.pill),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

/// The five most played, the first inverted.
class _TopTracks extends StatelessWidget {
  const _TopTracks(this.s);
  final RewindStats s;

  @override
  Widget build(BuildContext context) {
    if (s.topTracks.isEmpty) {
      return const VFootnote('No names for these plays.');
    }
    return VListSection(
      padding: EdgeInsets.zero,
      children: [
        for (final (i, t) in s.topTracks.indexed)
          VListRow(
            leading: SizedBox(
              width: 28,
              child: Text('${i + 1}', style: VText.doto(20)),
            ),
            title: t.title,
            subtitle: [
              if (t.artist.isNotEmpty) t.artist,
              if (t.heard > Duration.zero) VFormat.hm(t.heard),
            ].join(' · '),
            trailing: Text('${t.plays}×', style: VText.doto(15)),
            chevron: false,
          ),
      ],
    );
  }
}

/// Home's way into Rewind, shown from 11:11 to 11:15 with the time left.
class RewindCard extends ConsumerWidget {
  const RewindCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(rewindProvider(RewindPeriod.month)).value;
    return VCard(
      onTap: () => openRewind(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text('IT\'S 11:11 · REWIND', style: VText.eyebrow),
              ),
              const RewindCountdown(),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                VFormat.thousands(s?.heard.inMinutes ?? 0),
                style: VText.doto(44, weight: 900, height: 1),
              ),
              const SizedBox(width: 10),
              Flexible(child: Text('min this month', style: VText.secondary)),
            ],
          ),
          if (s != null && s.topTracks.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '#1 ${s.topTracks.first.title} · '
              '${VFormat.count(s.topTracks.first.plays, 'play')}',
              style: VText.inter(13, weight: 300),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (s != null && s.streak > 1)
            Text('${s.streak}-day streak', style: VText.inter(13, weight: 300)),
        ],
      ),
    );
  }
}

/// "3:42 LEFT" until 11:15.
class RewindCountdown extends StatefulWidget {
  const RewindCountdown({super.key, this.style});

  final TextStyle? style;

  @override
  State<RewindCountdown> createState() => _RewindCountdownState();
}

class _RewindCountdownState extends State<RewindCountdown> {
  late final Timer _tick = Timer.periodic(
    const Duration(seconds: 1),
    (_) => setState(() {}),
  );

  @override
  void initState() {
    super.initState();
    _tick; // starts it
  }

  @override
  void dispose() {
    _tick.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    if (!rewindOpenAt(now)) return const SizedBox.shrink();
    final left = rewindNextChange(now).difference(now);
    return Text(
      '${VFormat.clock(left)} LEFT',
      style: widget.style ?? VText.doto(13),
    );
  }
}

/// Opens Rewind: a section in a tablet's or desktop's sidebar, a page over
/// Home on a phone.
void openRewind(BuildContext context, {String from = 'Home'}) =>
    VLayout.of(context).framed
    ? context.go(Routes.rewind)
    : unawaited(context.push(Routes.rewind, extra: from));

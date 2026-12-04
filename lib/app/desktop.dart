import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/icons/v_icons.dart';
import '../core/layout.dart';
import '../core/theme/v_colors.dart';
import '../core/theme/v_text.dart';
import '../core/theme/v_tokens.dart';
import '../core/widgets/v_buttons.dart';
import '../core/widgets/v_ink.dart';
import '../data/providers.dart';
import '../features/common.dart';
import '../platform/local_music.dart';
import '../platform/playback_rules.dart';
import 'router.dart';

/// The desktop window: a sidebar on the left (the sections and the
/// playlists), the page in the middle (no wider than reads well), and a
/// now-playing bar along the bottom. Every page, the player included,
/// opens beside the sidebar.
class DesktopFrame extends StatefulWidget {
  const DesktopFrame({super.key, required this.router, required this.child});

  final GoRouter router;
  final Widget child;

  @override
  State<DesktopFrame> createState() => _DesktopFrameState();
}

class _DesktopFrameState extends State<DesktopFrame> {
  GoRouter get router => widget.router;
  bool _player = false;

  @override
  void initState() {
    super.initState();
    router.routerDelegate.addListener(_moved);
  }

  @override
  void dispose() {
    router.routerDelegate.removeListener(_moved);
    super.dispose();
  }

  /// The full player has the controls: the bar steps aside while it's
  /// open. (The router can move mid-build, so this waits for the frame.)
  void _moved() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final player = _here(router) == Routes.player;
      if (mounted && player != _player) setState(() => _player = player);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final ink = VInk.of(context);
    final insets = MediaQuery.paddingOf(context);
    // A tablet gets a rail of section icons; a desktop, the full sidebar.
    final rail = VLayout.of(context) == VLayout.tablet;
    final width = MediaQuery.sizeOf(context).width;
    final left = insets.left;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          // A phone on its side: clear of a camera cutout on the left.
          padding: EdgeInsets.only(left: left),
          child: SizedBox(
            // Shares of the window: a slim rail, or a fifth for the sidebar.
            width: rail
                ? (width * 0.1).clamp(72.0, 96.0)
                : (width * 0.19).clamp(200.0, 320.0),
            child: _Sidebar(router, rail: rail),
          ),
        ),
        // The line between the rail and the page: within the screen's safe
        // area, so it doesn't run through a phone's status bar or past its
        // gesture bar (a desktop window has none: the full height).
        Padding(
          padding: EdgeInsets.only(top: insets.top, bottom: insets.bottom),
          child: SizedBox(
            width: VSpace.hairline,
            child: ColoredBox(color: ink),
          ),
        ),
        Expanded(
          // The rail has taken the left inset; the pages start at the line.
          child: MediaQuery.removePadding(
            context: context,
            removeLeft: true,
            child: Column(
              children: [
                Expanded(child: widget.child),
                if (!_player) _NowPlayingBar(router),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The page on top, pushed pages (a playlist, the player) included.
String _here(GoRouter router) {
  final config = router.routerDelegate.currentConfiguration;
  return config.lastOrNull?.matchedLocation ?? config.uri.path;
}

class _Sidebar extends ConsumerStatefulWidget {
  const _Sidebar(this.router, {required this.rail});
  final GoRouter router;

  /// Icons with small labels under them, and no playlists (a tablet).
  final bool rail;

  @override
  ConsumerState<_Sidebar> createState() => _SidebarState();
}

class _SidebarState extends ConsumerState<_Sidebar> {
  GoRouter get router => widget.router;
  bool get rail => widget.rail;

  @override
  void initState() {
    super.initState();
    router.routerDelegate.addListener(_moved);
  }

  @override
  void dispose() {
    router.routerDelegate.removeListener(_moved);
    super.dispose();
  }

  /// The router moved. It can say so while the window is being built (its
  /// first page, at startup), so the sidebar redraws after that frame.
  void _moved() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  Widget build(BuildContext context) {
    final playlists = ref.watch(playlistsProvider).value ?? const [];
    return Builder(
      builder: (context) {
        final here = _here(router);
        final top = MediaQuery.paddingOf(context).top;
        return CustomScrollView(
          slivers: [
            SliverPadding(
              padding: rail
                  ? EdgeInsets.fromLTRB(8, 20 + top, 8, 8)
                  : EdgeInsets.fromLTRB(20, 28 + top, 12, 8),
              sliver: SliverList.list(
                children: [
                  if (!rail)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, bottom: 20),
                      child: Text('Idris', style: VText.doto(30, weight: 800)),
                    ),
                  _Item(
                    rail: rail,
                    icon: VIcon.home,
                    label: 'Home',
                    on: here == Routes.home,
                    onTap: () => router.go(Routes.home),
                  ),
                  _Item(
                    rail: rail,
                    icon: VIcon.library,
                    label: 'Library',
                    on: here == Routes.library,
                    onTap: () => router.go(Routes.library),
                  ),
                  _Item(
                    rail: rail,
                    icon: VIcon.phone,
                    // A rail has room for one short word.
                    label: rail ? localShortLabel : localLabel,
                    on: here == Routes.local,
                    onTap: () => _open(Routes.local),
                  ),
                  // From 11:11 to 11:15; open, it stays until left.
                  if ((ref.watch(rewindOpenProvider).value ?? false) ||
                      here == Routes.rewind)
                    _Item(
                      rail: rail,
                      icon: VIcon.rewind,
                      label: 'Rewind',
                      on: here == Routes.rewind,
                      onTap: () => _open(Routes.rewind),
                    ),
                  _Item(
                    rail: rail,
                    icon: VIcon.gear,
                    label: 'Settings',
                    on: here == Routes.settings,
                    onTap: () => router.go(Routes.settings),
                  ),
                  if (playlists.isNotEmpty && !rail)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(8, 28, 8, 8),
                      child: Text('PLAYLISTS', style: VText.eyebrow),
                    ),
                ],
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 0, 12, 24),
              sliver: SliverList.builder(
                itemCount: rail ? 0 : playlists.length,
                itemBuilder: (context, i) {
                  final s = playlists[i];
                  final route = Routes.playlist(s.id);
                  return _Item(
                    leading: PlaylistCover(s.playlist, size: 32, radius: 8),
                    label: s.title,
                    on: here == route,
                    onTap: () => _open(route),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  /// Switches to [route], as the sections do: never stacked, so a second
  /// click can't open it twice.
  void _open(String route) {
    if (_here(router) != route) router.go(route);
  }
}

class _Item extends StatelessWidget {
  const _Item({
    this.rail = false,
    required this.label,
    required this.on,
    required this.onTap,
    this.icon,
    this.leading,
  });

  final VIcon? icon;
  final Widget? leading;
  final String label;
  final bool on;
  final VoidCallback onTap;

  /// Icon over a small label (a tablet's rail).
  final bool rail;

  @override
  Widget build(BuildContext context) {
    final row = rail
        ? Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              children: [
                VIconView(icon!, size: 22),
                const SizedBox(height: 4),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: VText.inter(10.5, weight: on ? 600 : 400),
                ),
              ],
            ),
          )
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: [
                leading ??
                    SizedBox.square(
                      dimension: 32,
                      child: Center(child: VIconView(icon!, size: 20)),
                    ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: VText.inter(14, weight: on ? 600 : 400),
                  ),
                ),
              ],
            ),
          );
    return Semantics(
      button: true,
      selected: on,
      child: VTappable(
        haptic: false,
        onTap: onTap,
        // The section open now: inverted, as the playing track's row is.
        child: on
            ? ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: VInkScope.inverted(
                  context,
                  child: ColoredBox(color: VInk.of(context), child: row),
                ),
              )
            : row,
      ),
    );
  }
}

/// What's playing, along the bottom of the window: the track, the
/// controls and a progress line you can click to seek. Click the track for
/// the full player.
class _NowPlayingBar extends ConsumerWidget {
  const _NowPlayingBar(this.router);
  final GoRouter router;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    final t = s.current;
    if (t == null) return const SizedBox.shrink();
    final handler = ref.read(audioHandlerProvider);
    final playing = ref.watch(playingProvider).value ?? false;
    final pos = ref.watch(positionProvider).value ?? Duration.zero;
    final dur =
        ref.watch(durationProvider).value ??
        (t.durationMs > 0 ? Duration(milliseconds: t.durationMs) : null);
    final ink = VInk.of(context);

    void openPlayer() {
      if (_here(router) != Routes.player) {
        unawaited(router.push(Routes.player, extra: 0.0));
      }
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(
          top: BorderSide(color: ink, width: VSpace.hairline),
        ),
      ),
      child: SizedBox(
        height: 84 + MediaQuery.paddingOf(context).bottom,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            0,
            20,
            MediaQuery.paddingOf(context).bottom,
          ),
          child: Row(
            children: [
              Expanded(
                flex: 3,
                child: VTappable(
                  haptic: false,
                  onTap: openPlayer,
                  child: Row(
                    children: [
                      TrackArt(t.videoId, size: 52, radius: 10),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: VText.rowTitle,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              s.loading
                                  ? 'Opening…'
                                  : [
                                      if (t.channel.isNotEmpty) t.channel,
                                      if (s.source.isNotEmpty) s.source,
                                    ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: VText.secondary,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 4,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _Control(
                          icon: VIcon.shuffle,
                          label: 'Shuffle',
                          on: s.shuffle,
                          onTap: () => handler.setShuffle(!s.shuffle),
                        ),
                        _Control(
                          icon: VIcon.previous,
                          label: 'Previous',
                          onTap: () => unawaited(handler.skipToPrevious()),
                        ),
                        _Control(
                          icon: playing ? VIcon.pause : VIcon.play,
                          label: playing ? 'Pause' : 'Play',
                          big: true,
                          onTap: () => unawaited(handler.toggle()),
                        ),
                        _Control(
                          icon: VIcon.next,
                          label: 'Next',
                          onTap: s.canSkip
                              ? () => unawaited(handler.skipToNext())
                              : null,
                        ),
                        _Control(
                          icon: s.loop == Loop.one ? VIcon.loop : VIcon.loopAll,
                          label: 'Loop',
                          on: s.loop != Loop.off,
                          onTap: handler.cycleLoop,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        SizedBox(
                          width: 44,
                          child: Text(
                            VFormat.clock(pos),
                            textAlign: TextAlign.right,
                            style: VText.inter(11, weight: 300),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _Seek(
                            value: dur == null || dur.inMilliseconds == 0
                                ? 0
                                : pos.inMilliseconds / dur.inMilliseconds,
                            onSeek: dur == null
                                ? null
                                : (f) => handler.seek(dur * f),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 44,
                          child: Text(
                            dur == null ? '' : VFormat.clock(dur),
                            style: VText.inter(11, weight: 300),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              Expanded(
                flex: 3,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: _Control(
                    icon: VIcon.queue,
                    label: 'Open the player',
                    onTap: openPlayer,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Control extends StatelessWidget {
  const _Control({
    required this.icon,
    required this.label,
    this.onTap,
    this.on = false,
    this.big = false,
  });

  final VIcon icon;
  final String label;
  final VoidCallback? onTap;

  /// A toggle that's switched on (shuffle, loop): drawn inverted.
  final bool on;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final size = big ? 44.0 : 36.0;
    final glyph = VIconView(icon, size: big ? 22 : 18, strokeWidth: 1.8);
    return Semantics(
      button: true,
      label: label,
      child: Opacity(
        opacity: onTap == null ? VColors.disabledOpacity : 1,
        child: VTappable(
          haptic: false,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: SizedBox.square(
              dimension: size,
              child: big || on
                  ? DecoratedBox(
                      decoration: BoxDecoration(
                        color: VInk.of(context),
                        shape: BoxShape.circle,
                      ),
                      child: VInkScope.inverted(
                        context,
                        child: Center(child: glyph),
                      ),
                    )
                  : Center(child: glyph),
            ),
          ),
        ),
      ),
    );
  }
}

/// A thin progress line: click or drag along it to seek.
class _Seek extends StatelessWidget {
  const _Seek({required this.value, this.onSeek});

  final double value;
  final void Function(double fraction)? onSeek;

  @override
  Widget build(BuildContext context) {
    final ink = VInk.of(context);
    return LayoutBuilder(
      builder: (context, c) {
        void at(Offset p) => onSeek?.call((p.dx / c.maxWidth).clamp(0.0, 1.0));
        return MouseRegion(
          cursor: onSeek == null
              ? SystemMouseCursors.basic
              : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (d) => at(d.localPosition),
            onHorizontalDragUpdate: (d) => at(d.localPosition),
            child: SizedBox(
              height: 16,
              child: Center(
                child: Stack(
                  children: [
                    Container(height: 2, color: ink.withValues(alpha: 0.25)),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: value.clamp(0.0, 1.0),
                      child: Container(height: 2, color: ink),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

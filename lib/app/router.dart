import 'package:flutter/cupertino.dart';
import 'package:go_router/go_router.dart';

import '../core/layout.dart';
import '../core/theme/v_tokens.dart';
import '../features/home/home_page.dart';
import '../features/library/library_page.dart';
import '../features/local/local_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/player/player_page.dart';
import '../features/player/player_sheet.dart';
import '../features/playlist/playlist_page.dart';
import '../features/rewind/rewind_page.dart';
import '../features/rewind/rewind_story.dart';
import '../features/settings/about_page.dart';
import '../features/settings/settings_page.dart';
import 'shell.dart';

/// Every path in the app.
abstract final class Routes {
  static const home = '/home';
  static const library = '/library';
  static const settings = '/settings';
  static const welcome = '/welcome';
  static const player = '/player';
  static const about = '/about';
  static const local = '/local';
  static const rewind = '/rewind';
  static const rewindStory = '/rewind/story';
  static String playlist(int id) => '/playlist/$id';
}

final _rootKey = GlobalKey<NavigatorState>(debugLabel: 'root');

/// The app's routes; [onboarded] picks the first screen.
GoRouter buildRouter({required bool onboarded}) => GoRouter(
  navigatorKey: _rootKey,
  initialLocation: onboarded ? Routes.home : Routes.welcome,
  routes: [
    StatefulShellRoute.indexedStack(
      builder: (context, state, shell) => AppShell(shell: shell),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.home,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: HomePage()),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.library,
              pageBuilder: (context, state) => NoTransitionPage(
                child: LibraryPage(
                  offline: state.uri.queryParameters['view'] == 'offline',
                ),
              ),
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: Routes.settings,
              pageBuilder: (context, state) =>
                  const NoTransitionPage(child: SettingsPage()),
            ),
          ],
        ),
      ],
    ),
    GoRoute(
      parentNavigatorKey: _rootKey,
      path: '/playlist/:id',
      pageBuilder: (context, state) => CupertinoPage<void>(
        key: state.pageKey,
        child: PlaylistPage(id: int.parse(state.pathParameters['id']!)),
      ),
    ),
    GoRoute(
      parentNavigatorKey: _rootKey,
      path: Routes.player,
      // A see-through page: the player panel animates itself out of (and
      // back into) the mini player underneath.
      pageBuilder: (context, state) => CustomTransitionPage<void>(
        key: state.pageKey,
        opaque: false,
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
        transitionsBuilder: (_, _, _, child) => child,
        child: PlayerSheet(
          dock: state.extra is double ? state.extra! as double : shellMiniDock,
          child: const PlayerPage(),
        ),
      ),
    ),
    GoRoute(
      parentNavigatorKey: _rootKey,
      path: Routes.local,
      // A section in a tablet's or desktop's sidebar: it switches in, as
      // Home and Library do, rather than sliding over them.
      pageBuilder: (context, state) => VLayout.of(context).framed
          ? NoTransitionPage<void>(key: state.pageKey, child: const LocalPage())
          : CupertinoPage<void>(key: state.pageKey, child: const LocalPage()),
    ),
    GoRoute(
      parentNavigatorKey: _rootKey,
      path: Routes.rewind,
      // As "On this phone": a sidebar section in a window, a page on a
      // phone.
      pageBuilder: (context, state) => VLayout.of(context).framed
          ? NoTransitionPage<void>(
              key: state.pageKey,
              child: const RewindPage(),
            )
          : CupertinoPage<void>(
              key: state.pageKey,
              child: state.extra is String
                  ? RewindPage(from: state.extra! as String)
                  : const RewindPage(),
            ),
    ),
    GoRoute(
      parentNavigatorKey: _rootKey,
      path: Routes.rewindStory,
      pageBuilder: (context, state) => fadePage(state, const RewindStory()),
    ),
    GoRoute(
      parentNavigatorKey: _rootKey,
      path: Routes.about,
      pageBuilder: (context, state) =>
          CupertinoPage<void>(key: state.pageKey, child: const AboutPage()),
    ),
    GoRoute(
      parentNavigatorKey: _rootKey,
      path: Routes.welcome,
      pageBuilder: (context, state) => fadePage(state, const OnboardingPage()),
    ),
  ],
);

/// Full-screen pages fade in; nothing slides or bounces.
Page<void> fadePage(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: VMotion.standard,
    reverseTransitionDuration: VMotion.standard,
    transitionsBuilder: (context, animation, _, child) => FadeTransition(
      opacity: CurvedAnimation(parent: animation, curve: VMotion.curve),
      child: child,
    ),
  );
}

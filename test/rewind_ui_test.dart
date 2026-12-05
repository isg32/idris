import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:idris/app/router.dart';
import 'package:idris/core/format.dart';
import 'package:idris/data/providers.dart';
import 'package:idris/data/rewind.dart';
import 'package:idris/features/rewind/rewind_generating.dart';
import 'package:idris/features/rewind/rewind_page.dart';
import 'package:idris/features/rewind/rewind_story.dart';
import 'package:idris/features/settings/about_page.dart';
import 'package:idris/platform/audio_handler.dart';

class _NoSession extends SessionNotifier {
  @override
  SessionState build() => const SessionState();
}

RewindStats stats(RewindPeriod p, {int plays = 352}) => RewindStats(
  period: p,
  from: DateTime(2026, 12),
  heard: const Duration(minutes: 1284),
  plays: plays,
  tracks: 97,
  untimedPlays: 12,
  topTracks: [
    for (final (i, t) in [
      'No One Noticed',
      'Sienna (Visualizer)',
      'Justin Timberlake: Tiny Desk Concert (a very long title indeed)',
      'Back To Me',
      'Not For Radio',
    ].indexed)
      RewindTrack(
        videoId: 'v$i',
        title: t,
        artist: 'The Marías',
        plays: 38 - i * 5,
        heard: Duration(minutes: 150 - i * 20),
      ),
  ],
  topArtists: const [
    RewindArtist(name: 'The Marías', plays: 200, heard: Duration(minutes: 512)),
    RewindArtist(name: 'Tame Impala', plays: 90, heard: Duration(minutes: 233)),
    RewindArtist(name: 'El Marias', plays: 10, heard: Duration.zero),
  ],
  playsByHour: [
    for (var h = 0; h < 24; h++) h == 21 ? 50 : ((h - 21).abs() < 4 ? 40 : 3),
  ],
  streak: 12,
  bestStreak: 12,
  previousHeard: const Duration(minutes: 5910),
  first: DateTime(2026, 12, 1),
);

void main() {
  Future<void> show(
    WidgetTester t,
    Size size,
    Widget child, {
    int plays = 352,
  }) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_NoSession.new),
          artworkProvider.overrideWith((ref, id) async => null),
          rewindProvider.overrideWith(
            (ref, p) => Stream.value(stats(p, plays: plays)),
          ),
        ],
        child: CupertinoApp(home: child),
      ),
    );
    await t.pump();
    // Past "Generating your Rewind".
    await t.pump(rewindIntro);
    await t.pump();
  }

  for (final (name, size) in [
    ('a phone', const Size(390, 844)),
    ('a desktop window', const Size(1280, 800)),
  ]) {
    testWidgets('Rewind draws on $name', (t) async {
      await show(t, size, const RewindPage());
      expect(find.text('1,284'), findsOneWidget);
      expect(find.text('No One Noticed'), findsOneWidget);
      expect(find.text('The Marías'), findsWidgets);
      expect(find.text('MOSTLY AROUND 21:00'), findsOneWidget);
      expect(find.textContaining('4,626 to go'), findsOneWidget);
      // Another period.
      await t.tap(find.text('Year'));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('an empty period says so', (t) async {
    await show(t, const Size(390, 844), const RewindPage(), plays: 0);
    expect(find.text('Nothing played in this stretch yet.'), findsOneWidget);
  });

  testWidgets('Home\'s card', (t) async {
    await show(
      t,
      const Size(390, 844),
      const CupertinoPageScaffold(child: SafeArea(child: RewindCard())),
    );
    expect(find.text('IT\'S 11:11 · REWIND'), findsOneWidget);
    expect(find.textContaining('#1 No One Noticed'), findsOneWidget);
    expect(find.text('12-day streak'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('the stories go card by card to the share card', (t) async {
    await show(t, const Size(390, 844), const RewindStory());
    expect(find.text('1,284'), findsOneWidget);
    // Tap the right of the screen for the next card.
    Future<void> next() async {
      await t.tapAt(const Offset(330, 420));
      await t.pump(const Duration(milliseconds: 400));
    }

    await next();
    expect(find.text('YOUR #1 TRACK'), findsOneWidget);
    await next();
    expect(find.text('YOUR TOP ARTIST'), findsOneWidget);
    await next();
    expect(find.text('21:00'), findsOneWidget);
    await next();
    expect(find.text('Save image'), findsOneWidget);
    expect(find.text('Top Artists'), findsOneWidget);
    expect(find.text('Minutes Listened'), findsOneWidget);
    // And back.
    await t.tapAt(const Offset(40, 420));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('YOUR HOUR'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  for (final light in [false, true]) {
    testWidgets('the share card draws ${light ? 'light' : 'dark'}', (t) async {
      await show(
        t,
        const Size(1080 / 3, 1920 / 3),
        Center(child: ShareCard(stats(RewindPeriod.year), light: light)),
      );
      expect(find.text('2026'), findsOneWidget);
      expect(find.text('1  The Marías'), findsOneWidget);
      expect(find.text('1  No One Noticed'), findsOneWidget);
      expect(find.text('Top Hour'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('seven taps on the icon in About open Rewind', (t) async {
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const AboutPage()),
        GoRoute(
          path: Routes.rewind,
          builder: (_, state) => Text('REWIND OPEN FROM ${state.extra}'),
        ),
      ],
    );
    await t.pumpWidget(CupertinoApp.router(routerConfig: router));
    final icon = find.byType(Image).first;
    Future<void> taps(int n) async {
      for (var i = 0; i < n; i++) {
        await t.tap(icon);
        await t.pump(const Duration(milliseconds: 200));
      }
    }

    await taps(6);
    expect(find.textContaining('REWIND OPEN'), findsNothing);
    // A pause starts the count again.
    await t.pump(const Duration(seconds: 2));
    await taps(1);
    expect(find.textContaining('REWIND OPEN'), findsNothing);
    await taps(rewindTaps - 1);
    await t.pumpAndSettle();
    expect(find.text('REWIND OPEN FROM About'), findsOneWidget);
  });

  test('a short listen reads in seconds, not 0m', () {
    expect(VFormat.hm(const Duration(seconds: 41)), '41s');
    expect(VFormat.hm(Duration.zero), '0m');
    expect(VFormat.hm(const Duration(minutes: 95)), '1h 35m');
    // Rewind's total: seconds while small, so every song moves it.
    expect(VFormat.listened(const Duration(seconds: 175)), '2:55');
    expect(VFormat.listened(const Duration(seconds: 5)), '0:05');
    expect(VFormat.listened(const Duration(minutes: 1284)), '1,284');
  });

  testWidgets('Rewind opens on "Generating your Rewind"', (t) async {
    t.view.physicalSize = const Size(390, 844) * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [
          sessionProvider.overrideWith(_NoSession.new),
          rewindProvider.overrideWith((ref, p) => Stream.value(stats(p))),
        ],
        child: const CupertinoApp(home: RewindPage()),
      ),
    );
    await t.pump();
    // Worked out already, but the moment shows first.
    expect(find.text('Generating your Rewind'), findsOneWidget);
    expect(find.text('No One Noticed'), findsNothing);
    await t.pump(rewindIntro);
    await t.pump();
    expect(find.text('Generating your Rewind'), findsNothing);
    expect(find.text('No One Noticed'), findsOneWidget);
    await t.pumpWidget(const SizedBox.shrink());
  });
}

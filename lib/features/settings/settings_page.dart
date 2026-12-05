import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/router.dart';

import '../../core/format.dart';
import '../../core/icons/v_icons.dart';
import '../../core/theme/v_text.dart';
import '../../core/widgets/v_buttons.dart';
import '../../core/widgets/v_controls.dart';
import '../../core/widgets/v_glass.dart';
import '../../core/widgets/v_ink.dart';
import '../../core/widgets/v_list.dart';
import '../../core/widgets/v_page.dart';
import '../../core/widgets/v_progress.dart';
import '../../data/db/database.dart';
import '../../data/library.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../../platform/quality.dart';
import '../../platform/youtube.dart';
import '../common.dart';
import '../../platform/updater.dart';
import 'about_page.dart';
import 'update.dart';

/// Settings: quality, cache, Glyph, library, about.
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider).value ?? const Settings();
    final storage = ref.watch(storageProvider);
    final glyph = ref.watch(glyphAvailableProvider).value ?? false;
    final library = ref.read(libraryProvider);
    void set(String key, String value) =>
        unawaited(library.setPref(key, value));

    final used = storage.pinned + storage.auto;
    final limitBytes = s.cacheLimitBytes;
    final barMax = limitBytes == null ? used : storage.pinned + limitBytes;

    return VTabPage(
      title: 'Settings',
      children: [
        const SectionHeading('Playback'),
        VListSection(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Audio quality', style: VText.rowTitle),
                  const SizedBox(height: 10),
                  VSegmented<AudioQuality>(
                    segments: {for (final q in AudioQuality.values) q: q.label},
                    value: s.quality,
                    onChanged: (q) => set('quality', q.name),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '${s.quality.hint} Cached tracks keep the quality they '
                    'were saved at.',
                    style: VText.secondary,
                  ),
                ],
              ),
            ),
            VListRow(
              title: 'When a repeat count ends',
              subtitle: 'Default for new counts',
              trailing: VSegmented<RepeatEnd>(
                compact: true,
                segments: const {
                  RepeatEnd.stop: 'Stop',
                  RepeatEnd.next: 'Next',
                },
                value: s.repeatEnd,
                onChanged: (v) => set('repeatEnd', v.name),
              ),
            ),
            VListRow(
              title: 'Volume keys skip',
              subtitle:
                  'While music plays, even with the screen off: double-tap '
                  'or hold up for the next track, down for the previous. A '
                  'single tap still changes the volume.',
              trailing: VSwitch(
                value: s.volumeSkip,
                onChanged: (v) => set('volumeSkip', '$v'),
              ),
            ),
          ],
        ),

        const SectionHeading('Offline and cache'),
        VListSection(
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: Text('Storage used', style: VText.rowTitle),
                      ),
                      Text(formatBytes(used), style: VText.doto(22)),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _StorageBar(
                    pinned: barMax == 0 ? 0 : storage.pinned / barMax,
                    auto: barMax == 0 ? 0 : storage.auto / barMax,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 16,
                    runSpacing: 6,
                    children: [
                      _Legend(
                        filled: true,
                        text: 'Pinned ${formatBytes(storage.pinned)}',
                      ),
                      _Legend(
                        filled: false,
                        text:
                            'Auto ${formatBytes(storage.auto)}'
                            '${limitBytes == null ? '' : ' of ${s.cacheLimitGb} GB'}',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            VListRow(
              title: 'Cache limit',
              subtitle: 'Oldest unpinned tracks go first',
              trailing: _LimitStepper(
                gb: s.cacheLimitGb,
                onChanged: (gb) async {
                  await library.setPref('cacheLimitGb', '$gb');
                  await ref.read(cacheManagerProvider).evict();
                },
              ),
            ),
            VListRow(
              title: 'Pre-cache on Wi-Fi only',
              subtitle: 'Tracks you play are always cached',
              trailing: VSwitch(
                value: s.precacheWifiOnly,
                onChanged: (v) async {
                  await library.setPref('precacheWifiOnly', '$v');
                  ref.read(cacheManagerProvider).kick();
                },
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: VButton.ghost(
                'Clear auto cache · ${formatBytes(storage.auto)}',
                enabled: storage.auto > 0,
                onPressed: () => _confirmClear(context, ref, storage.auto),
              ),
            ),
          ],
        ),

        const SectionHeading('Look'),
        VListSection(
          children: [
            VListRow(
              title: 'Artwork (experimental)',
              subtitle:
                  'YouTube thumbnails in the mini player and on Home, '
                  'blurred behind the player. Off keeps Idris black and white.',
              trailing: VSwitch(
                value: s.artwork,
                onChanged: (v) => set('artwork', '$v'),
              ),
            ),
          ],
        ),

        if (glyph) ...[
          const SectionHeading('Glyph'),
          VListSection(
            children: [
              VListRow(
                title: 'Breathe while playing',
                subtitle:
                    'A slow glyph pulse on the back while Idris is open. '
                    'Needs Glyph debug mode, as in Veronica.',
                trailing: VSwitch(
                  value: s.glyph,
                  onChanged: (v) => set('glyph', '$v'),
                ),
              ),
            ],
          ),
        ],

        const SectionHeading('Library'),
        VListSection(
          children: [
            VListRow(
              title: 'Sync when the app opens',
              trailing: VSwitch(
                value: s.syncOnOpen,
                onChanged: (v) => set('syncOnOpen', '$v'),
              ),
            ),
            VListRow(
              title: 'Export library',
              subtitle: s.exportHistory
                  ? 'Playlists, pins and listening history, as JSON'
                  : 'Playlists and pins, as JSON',
              onTap: () => _export(context, ref, history: s.exportHistory),
            ),
            VListRow(
              title: 'Include listening history',
              subtitle: 'Every play Rewind counts, so a restore brings it back',
              trailing: VSwitch(
                value: s.exportHistory,
                onChanged: (v) => set('exportHistory', '$v'),
              ),
            ),
            VListRow(
              title: 'Import library',
              subtitle: 'Adds playlists and listening history from a file',
              onTap: () => _import(context, ref),
            ),
          ],
        ),

        const SectionHeading('About'),
        if (showsUpdate(ref.watch(updaterProvider))) ...[
          const UpdateCard(),
          const SizedBox(height: 12),
        ],
        VListSection(
          children: [
            VListRow(
              leading: Image.asset(
                'assets/icon/icon-base.png',
                width: 44,
                height: 44,
                fit: BoxFit.contain,
              ),
              title: 'Idris',
              subtitle: 'Version $kAppVersion · licences, developer',
              onTap: () => context.push(Routes.about),
            ),
            if (ref.watch(updaterProvider) is! UpdateUnsupported)
              const _CheckForUpdates(),
          ],
        ),
      ],
    );
  }
}

/// Settings › Check for updates: looks now, and says so when there's
/// nothing new.
class _CheckForUpdates extends ConsumerWidget {
  const _CheckForUpdates();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(updaterProvider);
    final checking = s is UpdateChecking;
    return VListRow(
      title: 'Check for updates',
      subtitle: switch (s) {
        UpdateChecking() => 'Checking GitHub…',
        UpdateUpToDate() => "You're on the latest",
        UpdateFailed(release: null, :final message) => message,
        _ when s.release != null => 'Idris ${s.release!.version} is out',
        _ => 'Updates come from GitHub, right here',
      },
      trailing: checking ? const VSpinner(size: 20) : null,
      chevron: false,
      onTap: checking
          ? null
          : () async {
              unawaited(HapticFeedback.selectionClick());
              final up = ref.read(updaterProvider.notifier);
              await up.check(manual: true);
              if (!context.mounted) return;
              if (ref.read(updaterProvider).release != null) {
                await showUpdateSheet(context);
              }
            },
    );
  }
}

class _StorageBar extends StatelessWidget {
  const _StorageBar({required this.pinned, required this.auto});

  final double pinned;
  final double auto;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final ink = VInk.of(context);
        final w = c.maxWidth;
        final p = (pinned.clamp(0, 1)) * w;
        final a = (auto.clamp(0, 1 - pinned.clamp(0, 1))) * w;
        return Container(
          height: 6,
          decoration: BoxDecoration(
            border: Border.all(color: ink),
            borderRadius: BorderRadius.circular(3),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: Row(
              children: [
                SizedBox(
                  width: p,
                  child: ColoredBox(color: ink),
                ),
                SizedBox(
                  width: a,
                  child: VHatched(width: a, height: 6),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend({required this.filled, required this.text});

  final bool filled;
  final String text;

  @override
  Widget build(BuildContext context) {
    final ink = VInk.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: filled ? ink : null,
            border: Border.all(color: ink),
            borderRadius: BorderRadius.circular(2),
          ),
          child: filled
              ? null
              : const ClipRRect(child: VHatched(width: 10, height: 10)),
        ),
        const SizedBox(width: 6),
        Text(text, style: VText.secondary),
      ],
    );
  }
}

class _LimitStepper extends StatelessWidget {
  const _LimitStepper({required this.gb, required this.onChanged});

  final int gb;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    const steps = Settings.cacheLimitSteps;
    final i = steps.contains(gb) ? steps.indexOf(gb) : 2;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        VCircleButton(
          icon: VIcon.minus,
          size: 30,
          onTap: i == 0 ? null : () => onChanged(steps[i - 1]),
        ),
        SizedBox(
          width: 72,
          child: Text(
            gb == 0 ? 'No limit' : '$gb GB',
            textAlign: TextAlign.center,
            style: VText.doto(gb == 0 ? 14 : 18),
          ),
        ),
        VCircleButton(
          icon: VIcon.plus,
          size: 30,
          onTap: i == steps.length - 1 ? null : () => onChanged(steps[i + 1]),
        ),
      ],
    );
  }
}

Future<void> _confirmClear(BuildContext context, WidgetRef ref, int bytes) =>
    showVSheet<void>(
      context,
      title: 'Clear auto cache',
      builder: (sheet) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Removes ${formatBytes(bytes)} of tracks you played. Pinned '
            'tracks stay. Anything removed streams (and caches) again next '
            'time.',
            style: VText.inter(14, height: 1.45),
          ),
          const SizedBox(height: 18),
          VButton.primary(
            'Clear',
            onPressed: () {
              unawaited(ref.read(cacheManagerProvider).clearAuto());
              Navigator.of(sheet).pop();
            },
          ),
          const SizedBox(height: 10),
          VButton.secondary('Keep', onPressed: () => Navigator.of(sheet).pop()),
        ],
      ),
    );

Future<void> _export(
  BuildContext context,
  WidgetRef ref, {
  required bool history,
}) async {
  final json = await ref.read(libraryProvider).exportJson(history: history);
  try {
    final path = await FilePicker.saveFile(
      dialogTitle: 'Export library',
      fileName: 'idris-library.json',
      mimeType: 'application/json',
      bytes: utf8.encode(json),
    );
    if (path == null) return;
  } on Object {
    await Clipboard.setData(ClipboardData(text: json));
  }
}

Future<void> _import(BuildContext context, WidgetRef ref) async {
  final picked = await FilePicker.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['json'],
  );
  final path = picked.isEmpty ? null : picked.first.path;
  if (path == null) return;
  final library = ref.read(libraryProvider);
  try {
    final text = await File(path).readAsString();
    final items = Library.parseExport(text);
    final listens = Library.parseListens(text);
    if (listens.isNotEmpty && context.mounted) {
      await _offerHistory(context, library, listens);
    }
    if (items.isEmpty) {
      if (!context.mounted) return;
      await showVSheet<void>(
        context,
        title: 'Import library',
        builder: (_) => Text(
          listens.isEmpty
              ? 'There are no playlists in this file.'
              : 'There are no playlists in this file, only listening history.',
          style: VText.body,
        ),
      );
      return;
    }
    // Each playlist is fetched from YouTube again, which takes a few
    // seconds each: show it happening, and say how it went.
    final run = _ImportRun(library, items);
    if (context.mounted) {
      unawaited(
        showVSheet<void>(
          context,
          title: 'Import library',
          builder: (sheet) => ValueListenableBuilder(
            valueListenable: run.state,
            builder: (_, p, _) => _ImportProgress(
              p,
              onRetry: () => unawaited(run.retry()),
              onDone: () => Navigator.of(sheet).pop(),
            ),
          ),
        ),
      );
    }
    await run.start();
    await library.setPref('onboarded', 'true');
    ref.read(cacheManagerProvider).kick();
  } on FormatException catch (e) {
    if (!context.mounted) return;
    await showVSheet<void>(
      context,
      title: 'Import library',
      builder: (_) => Text(e.message, style: VText.body),
    );
  }
}

typedef _Item = ({String id, bool pinned, String title});

/// An import: each playlist fetched from YouTube and added, the ones that
/// fail tried once more on their own, then again whenever asked.
class _ImportRun {
  _ImportRun(this.library, this.items)
    : state = ValueNotifier(_Importing(total: items.length));

  final Library library;
  final List<_Item> items;
  final ValueNotifier<_Importing> state;

  /// Every playlist, then (after a breath) the ones that failed, once.
  Future<void> start() async {
    await _fetch(items);
    if (state.value.failed.isNotEmpty) {
      await Future<void>.delayed(const Duration(seconds: 4));
      await _fetch([for (final f in state.value.failed) f.item], again: true);
    }
    state.value = state.value.copy(finished: true);
  }

  /// Tries the failed ones again (the sheet's Try again).
  Future<void> retry() async {
    final failed = [for (final f in state.value.failed) f.item];
    if (failed.isEmpty || !state.value.finished) return;
    state.value = state.value.copy(finished: false);
    await _fetch(failed, again: true);
    state.value = state.value.copy(finished: true);
  }

  Future<void> _fetch(List<_Item> list, {bool again = false}) async {
    state.value = state.value.copy(
      done: 0,
      total: list.length,
      retrying: again,
      failed: const [],
    );
    for (final item in list) {
      state.value = state.value.copy(current: _name(item));
      String? why;
      try {
        final id = await library.importPlaylist(await fetchPlaylist(item.id));
        if (item.pinned) await library.setPlaylistPinned(id, true);
      } on PlaylistError catch (e) {
        why = e.message;
      } on Object catch (e) {
        debugPrint('Import of ${item.id} failed: $e');
        why = 'Something went wrong fetching it.';
      }
      final p = state.value;
      state.value = p.copy(
        done: p.done + 1,
        added: why == null ? p.added + 1 : p.added,
        failed: why == null ? p.failed : [...p.failed, (item: item, why: why)],
      );
    }
  }
}

String _name(_Item i) => i.title.isEmpty ? i.id : i.title;

/// How far an import has got.
class _Importing {
  const _Importing({
    required this.total,
    this.done = 0,
    this.added = 0,
    this.current = '',
    this.failed = const [],
    this.retrying = false,
    this.finished = false,
  });

  /// In this pass (all of them, or the ones being tried again).
  final int total;
  final int done;

  /// Added so far, over every pass.
  final int added;
  final String current;

  /// Failed in the latest pass, and why.
  final List<({_Item item, String why})> failed;
  final bool retrying;
  final bool finished;

  _Importing copy({
    int? total,
    int? done,
    int? added,
    String? current,
    List<({_Item item, String why})>? failed,
    bool? retrying,
    bool? finished,
  }) => _Importing(
    total: total ?? this.total,
    done: done ?? this.done,
    added: added ?? this.added,
    current: current ?? this.current,
    failed: failed ?? this.failed,
    retrying: retrying ?? this.retrying,
    finished: finished ?? this.finished,
  );
}

/// The import sheet: each playlist as it's fetched, then how it went, with
/// the reason for any that couldn't be (grouped) and Try again.
class _ImportProgress extends StatelessWidget {
  const _ImportProgress(this.p, {required this.onRetry, required this.onDone});

  final _Importing p;
  final VoidCallback onRetry;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final byReason = <String, List<String>>{};
    for (final f in p.failed) {
      (byReason[f.why] ??= []).add(_name(f.item));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!p.finished) ...[
          Text(
            '${p.retrying ? 'Trying again: ' : 'Fetching '}${p.current}',
            style: VText.inter(14, height: 1.45),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 12),
          VBar(value: p.total == 0 ? 0 : p.done / p.total),
          const SizedBox(height: 8),
          Text(
            '${p.done} of ${p.total} · you can close this; it carries on',
            style: VText.footnote,
          ),
        ] else ...[
          Text(
            p.added == 0
                ? 'None of the playlists could be fetched.'
                : p.failed.isEmpty
                ? 'Added ${VFormat.count(p.added, 'playlist')}.'
                : 'Added ${VFormat.count(p.added, 'playlist')}; '
                      '${p.failed.length} couldn\'t be fetched.',
            style: VText.inter(14, height: 1.45),
          ),
          for (final MapEntry(key: why, value: names) in byReason.entries) ...[
            const SizedBox(height: 10),
            Text(why, style: VText.inter(13, weight: 600)),
            const SizedBox(height: 2),
            Text(names.join(', '), style: VText.footnote),
          ],
        ],
        const SizedBox(height: 18),
        if (p.finished && p.failed.isNotEmpty) ...[
          VButton.primary(
            'Try again (${p.failed.length})',
            onPressed: onRetry,
          ),
          const SizedBox(height: 10),
          VButton.secondary('Done', onPressed: onDone),
        ] else
          VButton.primary(p.finished ? 'Done' : 'Close', onPressed: onDone),
      ],
    );
  }
}

/// An export with listening history: merge it with this device's, or
/// leave it (playlists only). Merging skips plays already here.
Future<void> _offerHistory(
  BuildContext context,
  Library library,
  List<ListensCompanion> listens,
) async {
  final here = (await library.listenSpan()).count;
  final starts = [for (final l in listens) l.startedAt.value]..sort();
  String day(int ms) =>
      VFormat.longDate(DateTime.fromMillisecondsSinceEpoch(ms));
  if (!context.mounted) return;
  await showVSheet<void>(
    context,
    title: 'Listening history',
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'This file has ${listens.length} plays, from ${day(starts.first)} '
          'to ${day(starts.last)}. This device has $here.',
          style: VText.inter(14, height: 1.45),
        ),
        const SizedBox(height: 8),
        Text(
          'Merging keeps both and skips plays that are already here, so '
          'importing twice counts nothing twice.',
          style: VText.footnote,
        ),
        const SizedBox(height: 18),
        VButton.primary(
          'Merge history',
          onPressed: () async {
            Navigator.of(sheet).pop();
            String said;
            try {
              final added = await library.importListens(listens);
              said = added == 0
                  ? 'Every play in the file was already here.'
                  : 'Added ${VFormat.count(added, 'play')} to your history.';
            } on Object catch (e) {
              debugPrint('Importing listening history failed: $e');
              said = 'Couldn\'t add the listening history. Nothing changed.';
            }
            if (!context.mounted) return;
            await showVSheet<void>(
              context,
              title: 'Listening history',
              builder: (_) => Text(said, style: VText.body),
            );
          },
        ),
        const SizedBox(height: 10),
        VButton.secondary(
          'Playlists only',
          onPressed: () => Navigator.of(sheet).pop(),
        ),
      ],
    ),
  );
}

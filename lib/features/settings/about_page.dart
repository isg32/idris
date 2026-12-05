import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/v_text.dart';
import '../../core/widgets/v_list.dart';
import '../../core/widgets/v_page.dart';
import '../../platform/crash_log.dart';
import '../rewind/rewind_page.dart';

/// The version shown in About (keep in step with pubspec.yaml).
const String kAppVersion = '2.5.2';

/// The build number (pubspec.yaml's `+N`): what the Linux updater compares
/// (Android compares its own versionCode, which is built from it).
const int kAppBuild = 24;

/// Taps on the icon in About that open Rewind.
const rewindTaps = 7;

/// Settings → Idris: the app's mark, what it is, the licences and who made
/// it (as Veronica's About).
class AboutPage extends StatelessWidget {
  const AboutPage({super.key});

  static const _licences = [
    ('Doto', 'OFL'),
    ('Inter', 'OFL'),
    ('NewPipe Extractor', 'GPL-3.0'),
    ('youtube_explode_dart', 'BSD-3'),
    ('OkHttp', 'Apache 2.0'),
    ('just_audio', 'MIT'),
    ('audio_service', 'MIT'),
    ('drift', 'MIT'),
    ('nothing_glyph_interface', 'MIT'),
  ];

  @override
  Widget build(BuildContext context) {
    return VDetailPage(
      backLabel: 'Settings',
      title: 'About',
      children: [
        const _AppMark(),
        VListSection(
          header: const VEyebrow('Licences'),
          children: [
            for (final (name, licence) in _licences)
              VListRow(title: name, value: licence),
          ],
        ),
        VListSection(
          header: const VEyebrow('Developer'),
          children: [
            VListRow(
              leading: ClipOval(
                child: Image.asset(
                  'assets/images/developer.jpg',
                  width: 44,
                  height: 44,
                  fit: BoxFit.cover,
                ),
              ),
              title: 'Sapan Gajjar',
              subtitle: "You've probably guessed who made this app",
              chevron: false,
            ),
            for (final (title, handle, url) in const [
              ('GitHub', 'isg32', 'https://github.com/isg32'),
              (
                'LinkedIn',
                'sapangajjar101105',
                'https://www.linkedin.com/in/sapangajjar101105/',
              ),
            ])
              VListRow(
                title: title,
                value: handle,
                onTap: () => launchUrl(
                  Uri.parse(url),
                  mode: LaunchMode.externalApplication,
                ),
              ),
          ],
        ),
        VListSection(
          header: const VEyebrow('Help'),
          children: [
            VListRow(
              title: 'See a test crash report',
              subtitle: 'What Idris shows if something goes wrong',
              onTap: CrashLog.instance.test,
            ),
          ],
        ),
        const VFootnote(
          'Audio from your own YouTube playlists — nothing else. '
          'Nothing is collected or sent anywhere but YouTube.',
        ),
      ],
    );
  }
}

/// The app's icon, big, with the name in Doto, the version and a line.
/// Tapping the icon seven times in a row opens Rewind, at any hour (it's
/// otherwise only on Home from 11:11 to 11:15).
class _AppMark extends StatefulWidget {
  const _AppMark();

  @override
  State<_AppMark> createState() => _AppMarkState();
}

class _AppMarkState extends State<_AppMark> {
  /// Taps that count towards [rewindTaps]: each within a second and a half
  /// of the one before.
  int _taps = 0;
  Timer? _pause;

  void _tap() {
    _pause?.cancel();
    _pause = Timer(const Duration(milliseconds: 1500), () => _taps = 0);
    if (++_taps < rewindTaps) return;
    _taps = 0;
    unawaited(HapticFeedback.mediumImpact());
    openRewind(context, from: 'About');
  }

  @override
  void dispose() {
    _pause?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        children: [
          GestureDetector(
            onTap: _tap,
            child: Image.asset(
              'assets/icon/icon-base.png',
              width: 150,
              height: 150,
              fit: BoxFit.contain,
            ),
          ),
          const SizedBox(height: 18),
          Text('Idris', style: VText.doto(40, height: 1)),
          const SizedBox(height: 8),
          Text('Version $kAppVersion', style: VText.inter(13, weight: 300)),
          const SizedBox(height: 4),
          Text(
            'Idris is a last name of someone who belongs to my heart, a very dear person to me. it was tragic but well, here we are.',
            textAlign: TextAlign.center,
            style: VText.secondary,
          ),
        ],
      ),
    );
  }
}

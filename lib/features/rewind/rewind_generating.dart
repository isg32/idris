import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/v_text.dart';
import '../../core/widgets/v_progress.dart';

/// How long "Generating your Rewind" shows at least, each time Rewind is
/// opened: long enough to read, so the numbers arrive as a reveal rather
/// than a flicker (the counting itself takes a moment under that).
const rewindIntro = Duration(milliseconds: 1200);

/// Done once [rewindIntro] has passed since Rewind was opened; starts again
/// the next time (autoDispose).
final rewindIntroProvider = FutureProvider.autoDispose<void>(
  (ref) => Future<void>.delayed(rewindIntro),
);

/// While Rewind is worked out: a row of dots filling one by one, and what
/// it's doing.
class RewindGenerating extends StatefulWidget {
  const RewindGenerating({super.key});

  @override
  State<RewindGenerating> createState() => _RewindGeneratingState();
}

class _RewindGeneratingState extends State<RewindGenerating>
    with SingleTickerProviderStateMixin {
  static const _dots = 8;

  late final _fill = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _fill.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedBuilder(
            animation: _fill,
            builder: (_, _) => VDots(
              filled: (_fill.value * (_dots + 1)).floor(),
              total: _dots,
              size: 12,
              gap: 10,
              square: true,
            ),
          ),
          const SizedBox(height: 28),
          Text(
            'Generating your Rewind',
            textAlign: TextAlign.center,
            style: VText.doto(26, weight: 800, height: 1.1),
          ),
          const SizedBox(height: 10),
          Text(
            'Counting every minute you listened, up to this one',
            textAlign: TextAlign.center,
            style: VText.secondary,
          ),
        ],
      ),
    );
  }
}

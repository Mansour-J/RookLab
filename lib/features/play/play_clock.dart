import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The time that one side has left. Counts down while it is that side's turn.
class PlayClock extends ConsumerStatefulWidget {
  const PlayClock({super.key, required this.side});

  final Side side;

  @override
  ConsumerState<PlayClock> createState() => _PlayClockState();
}

class _PlayClockState extends ConsumerState<PlayClock> {
  late final Timer _timer;
  late int _seconds = _secondsLeft();

  /// A second counts until it is over, so that the clock only shows zero when the time is up.
  int _secondsLeft() =>
      (ref.read(playProvider.notifier).timeLeft(widget.side).inMilliseconds / 1000).ceil();

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) {
      if (ref.read(playProvider) == null) return;
      final seconds = _secondsLeft();
      if (seconds != _seconds) setState(() => _seconds = seconds);
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isTurn = ref.watch(
      playProvider.select(
        (state) => state != null && state.end == null && state.line.position.turn == widget.side,
      ),
    );
    ref.listen(playProvider, (_, state) {
      if (state != null) setState(() => _seconds = _secondsLeft());
    });
    final isShort = _seconds < 20;
    final (background, foreground) = switch (null) {
      _ when isShort && isTurn => (colors.errorContainer, colors.onErrorContainer),
      _ when isTurn => (colors.primaryContainer, colors.onPrimaryContainer),
      _ => (colors.surfaceContainer, colors.onSurface),
    };
    final (minutes, seconds) = (_seconds ~/ 60, _seconds % 60);
    return Semantics(
      label: l10n.spokenTimeLeft(minutes, seconds),
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(color: background, borderRadius: AppTheme.controlRadius),
        child: Text(
          '$minutes:${'$seconds'.padLeft(2, '0')}',
          style: theme.textTheme.titleLarge?.copyWith(
            color: foreground,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }
}

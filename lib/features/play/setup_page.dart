import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Chess, Position, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/pairing_bar.dart';
import 'package:rooklab/features/play/pasted_start.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_setup.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The page on which a game between two people, or between two bots, is set up: the choices, and below them
/// the button that starts it.
class SetupPage extends ConsumerWidget {
  const SetupPage({super.key, required this.onStart, required this.children});

  /// Null if there can be no such game.
  final VoidCallback? onStart;
  final List<Widget> children;

  static const _maxContentWidth = 560.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final position = ref.watch(playStartProvider)?.position;
    return Scaffold(
      appBar: AppBar(
        title: Text(position == null ? l10n.destinationPlay : l10n.playFromPosition),
        actions: [
          if (position != null)
            IconButton(
              onPressed: ref.read(playStartProvider.notifier).clear,
              tooltip: l10n.cancel,
              icon: const Icon(Icons.close),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    // The position is at the top, and what leads to it is at the bottom.
                    key: ValueKey(position == null),
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      const PairingBar(),
                      if (position != null)
                        StartPreview((
                          position: position,
                          side: Side.white,
                        ), text: position.turn == Side.white ? l10n.whiteToMove : l10n.blackToMove),
                      ...children,
                      if (position == null) const PastedStart(),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: onStart,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(l10n.startGame),
                    ),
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

/// A part of a [SetupPage]. The [explanation] is below its title.
class SetupSection extends StatelessWidget {
  const SetupSection({super.key, required this.title, this.explanation, required this.children});

  final String title;
  final String? explanation;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (explanation case final explanation?) ...[
          FaintText(explanation),
          const SizedBox(height: 8),
        ],
        ...children,
      ],
    ),
  );
}

/// What explains a choice.
class FaintText extends StatelessWidget {
  const FaintText(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
    );
  }
}

/// A choice between the ordinary start and one of Chess960, for those who can play that.
class StartKindSection extends ConsumerWidget {
  const StartKindSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return SetupSection(
      title: l10n.startPosition,
      children: [
        ChoiceBar<StartKind>(
          choices: [
            (value: StartKind.ordinary, label: l10n.ordinaryStart, icon: null),
            (value: StartKind.chess960, label: 'Chess960', icon: null),
          ],
          selected: ref.watch(startKindProvider),
          onSelected: (kind) => unawaited(ref.read(startKindProvider.notifier).select(kind)),
        ),
        const SizedBox(height: 8),
        FaintText(l10n.aboutChess960),
      ],
    );
  }
}

/// Starts a game in which nobody in particular is the user: from the position that was chosen elsewhere, or
/// as [StartKindSection] says.
void startBetween(
  WidgetRef ref,
  GameSetup setup, {
  required String userName,
  required bool canBeChess960,
}) {
  final Position from;
  if (ref.read(playStartProvider) case (:final position, side: _)) {
    from = position;
  } else if (canBeChess960 && ref.read(startKindProvider) == StartKind.chess960) {
    from = Chess960.start(math.Random().nextInt(Chess960.count));
  } else {
    from = Chess.initial;
  }
  ref.read(playProvider.notifier).start(setup, userName: userName, from: from);
  ref.read(playStartProvider.notifier).clear();
}

import 'dart:async';

import 'package:dartchess/dartchess.dart' show Position;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/engine/piece_count.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/choose_games.dart';
import 'package:rooklab/notation/load_dialog.dart';

/// Lets a game begin in a position that the user has as text, or where another game stopped.
class PastedStart extends ConsumerWidget {
  const PastedStart({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    Future<void> ask() async {
      final game = await showLoadDialog(
        context,
        paste: true,
        title: l10n.playFromPosition,
        explanation: l10n.startsAtLastMove,
        action: l10n.useStart,
        chooseFiles: ref.read(chooseGameTextsProvider),
        problemIn: (game) => switch (Game(game.toEnd().position).status) {
          // How the game got there is of no interest to the next one.
          GameOver(:final ending) => l10n.startIsOver(ending.name),
          GameOngoing() => null,
        },
      );
      if (game == null || !context.mounted) return;
      final position = game.toEnd().position;
      ref.read(playStartProvider.notifier).select(position, position.turn);
    }

    return ListTile(
      title: Text(l10n.playFromPosition),
      subtitle: Text(l10n.explainPastedStart),
      trailing: const Icon(Icons.content_paste),
      onTap: () => unawaited(ask()),
    );
  }
}

/// Says so if the computer cannot play from [position].
class ImpossibleStartNotice extends StatelessWidget {
  const ImpossibleStartNotice({super.key, required this.position});

  final Position position;

  @override
  Widget build(BuildContext context) => position.hasTooManyPieces
      ? Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Notice.warning(AppLocalizations.of(context).tooManyPiecesToPlay),
        )
      : const SizedBox();
}

/// Says so if the [opponent] does not know the kind of chess that begins in [position].
class Chess960Notice extends StatelessWidget {
  const Chess960Notice({super.key, required this.position, required this.opponent});

  final Position position;
  final Opponent opponent;

  @override
  Widget build(BuildContext context) =>
      position.castlesAsInChess960 && opponent is! StockfishOpponent
      ? Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Notice.warning(AppLocalizations.of(context).chess960Start),
        )
      : const SizedBox();
}

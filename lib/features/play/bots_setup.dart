import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_prompt.dart';
import 'package:rooklab/engine/piece_count.dart';
import 'package:rooklab/features/play/bot_match.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/help_switches.dart';
import 'package:rooklab/features/play/pasted_start.dart';
import 'package:rooklab/features/play/play_setup.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/play/player_names.dart';
import 'package:rooklab/features/play/setup_page.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Lets the user choose two bots that play each other.
class BotsSetup extends ConsumerWidget {
  const BotsSetup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (forWhite, forBlack) = (botChoices[Side.white]!, botChoices[Side.black]!);
    final setup = GameSetup.between(
      white: ref.watch(forWhite.opponent),
      black: ref.watch(forBlack.opponent),
      // How long each takes for a move does not depend on what is left, so a clock would say little.
      timeControl: null,
    );
    // Maia has only learnt from ordinary games, and the old programs know no others.
    final canBeChess960 = setup.white is StockfishOpponent && setup.black is StockfishOpponent;
    final position = ref.watch(playStartProvider)?.position;

    Future<void> start() async {
      final isReady = await askForDownloads(context, ref, {
        ...setup.downloads,
        if (ref.read(helpProvider).within(setup).needsEngine) Download.stockfish,
      });
      if (!isReady || !context.mounted) return;
      startBetween(ref, setup, userName: l10n.you, canBeChess960: canBeChess960);
    }

    return SetupPage(
      startLabel: l10n.watchMatch(setup.nameOf(Side.white, l10n), setup.nameOf(Side.black, l10n)),
      onStart: (position?.hasTooManyPieces ?? false) ? null : start,
      children: [
        if (position != null) ImpossibleStartNotice(position: position),
        if (position != null)
          Chess960Notice(
            position: position,
            opponent: ref.watch((setup.white is StockfishOpponent ? forBlack : forWhite).opponent),
          ),
        SetupSection(title: l10n.white, children: [OpponentPicker(forWhite)]),
        SetupSection(title: l10n.black, children: [OpponentPicker(forBlack)]),
        if (canBeChess960 && position == null) const StartKindSection(),
        SetupSection(
          title: l10n.matchSpeed,
          explanation: l10n.explainMatchSpeed,
          children: [
            ChoiceBar<MatchSpeed>(
              choices: [
                for (final speed in MatchSpeed.values)
                  (value: speed, label: speed.inWords(l10n), icon: null),
              ],
              selected: ref.watch(matchSpeedProvider),
              onSelected: (speed) => unawaited(ref.read(matchSpeedProvider.notifier).select(speed)),
            ),
          ],
        ),
        HelpSwitch(
          matchBarProvider,
          title: l10n.evaluationBar,
          subtitle: l10n.explainEvaluationBar,
        ),
      ],
    );
  }
}

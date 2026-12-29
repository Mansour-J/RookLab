import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_prompt.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/setting.dart';

/// How the engine helps the user during a game.
class HelpSwitches extends ConsumerWidget {
  const HelpSwitches({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final help = ref.watch(helpProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The first line of the page, and true for all of it.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            l10n.forGamesAgainstComputer,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        ),
        SwitchesTitle(l10n.help),
        if (!ref.watch(isReadyProvider(Download.stockfish)))
          ListTile(
            leading: Icon(Icons.download, color: theme.colorScheme.primary),
            title: Text(l10n.needsStockfish),
            trailing: TextButton(
              onPressed: () => unawaited(askForDownloads(context, ref, {Download.stockfish})),
              child: Text(l10n.download),
            ),
          ),
        const _Comments(),
        HelpSwitch(
          pauseAtBlundersProvider,
          title: l10n.pauseAtBlunders,
          subtitle: l10n.explainPauseAtBlunders,
        ),
        if (help.pausesAtBlunders)
          HelpSwitch(
            pauseAtMistakesProvider,
            title: l10n.pauseAtMistakes,
            subtitle: l10n.explainPauseAtMistakes,
            isDetail: true,
          ),
        HelpSwitch(
          explainMovesProvider,
          title: l10n.explainMoves,
          subtitle: l10n.aboutExplainMoves,
        ),
        HelpSwitch(
          judgeOpponentProvider,
          title: l10n.judgeOpponent,
          subtitle: l10n.explainJudgeOpponent,
        ),
        HelpSwitch(
          playEvaluationBarProvider,
          title: l10n.evaluationBar,
          subtitle: l10n.explainEvaluationBar,
        ),
        if (help.hasBar)
          HelpSwitch(
            playEvaluationNumberProvider,
            title: l10n.evaluationNumber,
            subtitle: l10n.explainEvaluationNumber,
            isDetail: true,
          ),
      ],
    );
  }
}

/// What the switches below it are about.
class SwitchesTitle extends StatelessWidget {
  const SwitchesTitle(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Semantics(
        container: true,
        header: true,
        child: Text(
          text,
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
        ),
      ),
    );
  }
}

/// What the setup of a game asks about help. The rest is on a page of its own.
class HelpChoice extends ConsumerWidget {
  const HelpChoice({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HelpSwitch(withoutHelpProvider, title: l10n.withoutHelp, subtitle: l10n.explainWithoutHelp),
        _Comments(isPossible: !ref.watch(withoutHelpProvider)),
      ],
    );
  }
}

class _Comments extends StatelessWidget {
  const _Comments({this.isPossible = true});

  final bool isPossible;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return HelpSwitch(
      playFeedbackProvider,
      title: l10n.playFeedback,
      subtitle: l10n.explainPlayFeedback,
      isPossible: isPossible,
    );
  }
}

/// A switch for one [setting].
class HelpSwitch extends ConsumerWidget {
  const HelpSwitch(
    this.setting, {
    super.key,
    required this.title,
    this.subtitle,
    this.isDetail = false,
    this.isBelowMessage = false,
    this.isPossible = true,
  });

  final SettingProvider<bool> setting;
  final String title;
  final String? subtitle;

  /// Whether it belongs to the switch above it.
  final bool isDetail;

  /// Whether it stands below an `ExerciseMessage`, and lines up with the text there.
  final bool isBelowMessage;

  /// Whether another choice leaves room for this one. If not, it is off, but it is not forgotten.
  final bool isPossible;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListTileTheme.merge(
    // There is little room below a message on a small phone.
    minTileHeight: isBelowMessage ? 48 : null,
    minVerticalPadding: isBelowMessage ? 0 : null,
    child: SwitchTile(
      contentPadding: EdgeInsetsDirectional.only(
        start: isBelowMessage
            ? 50
            : isDetail
            ? 40
            : 16,
        end: 24,
      ),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle!),
      value: isPossible && ref.watch(setting),
      onChanged: isPossible ? (isOn) => unawaited(ref.read(setting.notifier).select(isOn)) : null,
    ),
  );
}

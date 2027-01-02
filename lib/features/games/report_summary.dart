import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/piece_count.dart';
import 'package:rooklab/exercises/review_words.dart';
import 'package:rooklab/features/games/evaluation_chart.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/notation/limit_words.dart';
import 'package:rooklab/notation/score_tile.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/training/opening_builder.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';

/// How the game went as a whole.
class ReportSummary extends ConsumerWidget {
  const ReportSummary(this.id, {super.key, required this.onMoment});

  final String id;

  /// Called when the user has chosen one of the key moments.
  final VoidCallback onMoment;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(reportProvider(id));
    final report = state?.report;
    if (state == null) return const SizedBox();
    if (report == null && state.game.start.position.hasTooManyPieces) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Text(l10n.tooManyPiecesForEngine, textAlign: TextAlign.center),
        ),
      );
    }
    if (report == null) {
      return Center(
        child: SingleChildScrollView(padding: const EdgeInsets.all(16), child: _NoReport(id)),
      );
    }

    // There can be a report already while a new one is being made.
    final (progress, hasFailed) = ref.watch(
      gameAnalyserProvider.select((it) => (it.progressOf(id), it.failed == id)),
    );
    final controller = ref.read(reportProvider(id).notifier);
    final moments = state.keyMoments;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      children: [
        if (progress != null || hasFailed) ...[_NoReport(id), const SizedBox(height: 16)],
        EvaluationChart(report: report, index: state.index, onSelected: controller.goToMove),
        const SizedBox(height: 12),
        // Before the numbers, or it would be below the edge of a phone.
        if (moments.isEmpty)
          Text(l10n.noMistakes)
        else
          FilledButton.icon(
            onPressed: controller.startPractice,
            icon: const Icon(Icons.fitness_center),
            label: Text(l10n.practiseMistakes(moments.length)),
          ),
        const SizedBox(height: 12),
        _Numbers(report),
        if (state.side case final side?) _InRepertoire(state.game, side, controller),
        const SizedBox(height: 16),
        Text(l10n.iPlayed, style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        ChoiceBar<Side?>(
          choices: [
            (value: Side.white, label: l10n.white, icon: null),
            (value: Side.black, label: l10n.black, icon: null),
            (value: null, label: l10n.neither, icon: null),
          ],
          selected: state.side,
          onSelected: controller.setSide,
        ),
        if (moments.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(l10n.keyMoments, style: theme.textTheme.titleSmall),
          for (final moment in moments)
            _Moment(
              moment,
              onTap: () {
                controller.goToReviewed(moment);
                onMoment();
              },
            ),
        ],
        const SizedBox(height: 16),
        _Thoroughness(id, report, isBusy: progress != null || hasFailed),
      ],
    );
  }
}

/// Where the game left the repertoire of the user.
class _InRepertoire extends ConsumerWidget {
  const _InRepertoire(this.game, this.side, this.controller);

  final Game game;
  final Side side;
  final ReportController controller;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final studies = ref.watch(openingStudiesProvider);
    final found = departureIn([...ref.watch(savedRepertoiresProvider), ...studies], game, side);
    if (found == null) return const SizedBox();
    final (:saved, :departure) = found;
    final Departure(:move, :ply, :expected) = departure;
    final isStudy = studies.contains(saved);
    final faint = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: AsButton(
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.checklist, color: faint),
          title: Text(
            expected == null
                ? l10n.repertoireEnded(move.numbered)
                : l10n.leftRepertoire(move.numbered, expected.san),
          ),
          subtitle: Text(saved.name),
          trailing: IconButton(
            onPressed: () => isStudy
                ? ref.read(openStudyPageProvider)(saved.id)
                : context.go('/training/repertoire/${saved.id}'),
            tooltip: isStudy ? l10n.studyOpenIt : l10n.openRepertoire,
            icon: const Icon(Icons.open_in_new),
          ),
          onTap: () => controller.goToMove(ply),
        ),
      ),
    );
  }
}

/// What kind of report this is, and the way to a better one.
class _Thoroughness extends ConsumerWidget {
  const _Thoroughness(this.id, this.report, {required this.isBusy});

  final String id;
  final GameReport report;

  /// Whether another report is on its way already, or has failed.
  final bool isBusy;

  void _makeDeep(BuildContext context, WidgetRef ref) {
    ref.read(gameAnalyserProvider.notifier).analyse([id], kind: ReportKind.deep);
    // The top says how far it is.
    final position = Scrollable.of(context).position;
    final duration = Motion.of(context, Motion.standard);
    if (duration == Duration.zero) {
      position.jumpTo(0);
    } else {
      unawaited(position.animateTo(0, duration: duration, curve: Curves.easeOut));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final GameReport(:isDeep, :limit) = report;
    return Wrap(
      spacing: 16,
      runSpacing: 4,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '${isDeep ? l10n.deepReport : l10n.quickReport} · ${limit.inWords(l10n)}',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        if (!isDeep && !isBusy)
          OutlinedButton.icon(
            onPressed: () => _makeDeep(context, ref),
            icon: const Icon(Icons.query_stats),
            label: Text(l10n.makeDeepReport),
          ),
      ],
    );
  }
}

/// The numbers of both sides next to each other.
class _Numbers extends StatelessWidget {
  const _Numbers(this.report);

  final GameReport report;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final white = report[Side.white];
    final black = report[Side.black];

    TableRow row(
      String label,
      String Function(SideReport side) valueOf, {
      String? explanation,
      TextStyle? style,
      IconData? icon,
      Color? color,
    }) {
      final text = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 18, color: color), const SizedBox(width: 10)],
          Flexible(child: Text(label, style: theme.textTheme.bodyMedium)),
        ],
      );
      return TableRow(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 5),
            child: explanation == null
                ? text
                : Tooltip(
                    message: explanation,
                    triggerMode: TooltipTriggerMode.tap,
                    showDuration: const Duration(seconds: 6),
                    margin: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: [
                        Flexible(child: text),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.info_outline,
                          size: 16,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ],
                    ),
                  ),
          ),
          for (final side in [white, black])
            Text(
              valueOf(side),
              textAlign: TextAlign.end,
              style: (style ?? theme.textTheme.bodyLarge)?.copyWith(
                color: style == null ? null : theme.colorScheme.forAccuracy(side.accuracy ?? 100),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
        ],
      );
    }

    return Table(
      columnWidths: const {
        0: FlexColumnWidth(),
        1: IntrinsicColumnWidth(),
        2: IntrinsicColumnWidth(),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          children: [
            const SizedBox(),
            for (final name in [l10n.white, l10n.black])
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 24),
                child: Text(name, textAlign: TextAlign.end, style: theme.textTheme.labelLarge),
              ),
          ],
        ),
        row(
          l10n.accuracy,
          (side) => switch (side.accuracy) {
            final accuracy? => l10n.accuracyOf('${accuracy.round()}'),
            null => '–',
          },
          explanation: l10n.explainAccuracy,
          style: theme.textTheme.titleLarge,
        ),
        row(
          l10n.averageLoss,
          (side) => '${side.averageLoss ?? '–'}',
          explanation: l10n.explainAverageLoss,
        ),
        row(
          l10n.bestMoves,
          (side) => '${side.bestMoves}',
          icon: Icons.star,
          color: colors.goodMove,
        ),
        row(
          l10n.inaccuracies,
          (side) => '${side.count(Judgement.inaccuracy)}',
          icon: Icons.help,
          color: colors.inaccuracy,
        ),
        row(
          l10n.mistakes,
          (side) => '${side.count(Judgement.mistake)}',
          icon: Icons.error,
          color: colors.mistake,
        ),
        row(
          l10n.blunders,
          (side) => '${side.count(Judgement.blunder)}',
          icon: Icons.cancel,
          color: colors.blunder,
        ),
        row(
          l10n.missedChances,
          (side) => '${side.missedChances}',
          explanation: l10n.explainMissedChances,
        ),
      ],
    );
  }
}

class _Moment extends StatelessWidget {
  const _Moment(this.move, {required this.onTap});

  final ReviewedMove move;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return AsButton(
      child: InkWell(
        onTap: onTap,
        borderRadius: const BorderRadius.all(Radius.circular(8)),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: context.hasMouse ? 40 : 48),
          child: Row(
            children: [
              Icon(move.icon, size: 20, color: move.color(theme.colorScheme)),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  move.headline(l10n),
                  semanticsLabel: move.spokenHeadline(l10n),
                  style: theme.textTheme.bodyLarge,
                ),
              ),
              const SizedBox(width: 8),
              ScoreTile(move.after.score),
            ],
          ),
        ),
      ),
    );
  }
}

/// How thorough the report is to be. The same as in the settings.
class _KindChoice extends ConsumerWidget {
  const _KindChoice();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final kind = ref.watch(reportKindProvider);
    final limit = ref.watch(thriftProvider)(ref.watch(kind.limitProvider));
    return Column(
      children: [
        ChoiceBar<ReportKind>(
          choices: [
            (value: ReportKind.quick, label: l10n.quick, icon: null),
            (value: ReportKind.deep, label: l10n.deep, icon: null),
          ],
          selected: kind,
          onSelected: (kind) => unawaited(ref.read(reportKindProvider.notifier).select(kind)),
        ),
        const SizedBox(height: 4),
        Text(
          limit.inWords(l10n),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// Offers to analyse the game, or tells how far that is.
class _NoReport extends ConsumerWidget {
  const _NoReport(this.id);

  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(gameAnalyserProvider);
    final analyser = ref.read(gameAnalyserProvider.notifier);
    final progress = state.progressOf(id);
    final isMissing = !ref.watch(isReadyProvider(Download.stockfish));
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          children: [
            if (progress != null) ...[
              Text(
                progress == 0
                    ? l10n.waitingForEngine
                    : l10n.analysingGame((progress * 100).floor()),
              ),
              const SizedBox(height: 12),
              ExcludeSemantics(child: LinearProgressIndicator(value: progress)),
              const SizedBox(height: 8),
              TextButton(onPressed: () => analyser.cancel(id), child: Text(l10n.cancel)),
            ] else ...[
              Text(
                state.failed != id
                    ? l10n.explainAnalysis
                    : isMissing
                    ? l10n.needsStockfish
                    : l10n.analysisFailed,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              if (state.failed != id) ...[const _KindChoice(), const SizedBox(height: 16)],
              FilledButton.icon(
                onPressed: () => analyser.analyse([id], kind: state.kinds[id]),
                icon: const Icon(Icons.query_stats),
                label: Text(state.failed == id && !isMissing ? l10n.tryAgain : l10n.analyse),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

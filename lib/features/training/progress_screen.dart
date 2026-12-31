import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/own_games_progress.dart';
import 'package:rooklab/features/training/progress_parts.dart';
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/theme_progress.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

/// What the user has done, how it went over time, and what is worth practising.
class ProgressScreen extends ConsumerWidget {
  const ProgressScreen({super.key});

  /// Room for one of the two columns.
  static const _minWidth = 360.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasBegun = ref.watch(trainingProvider.select((state) => !state.isEmpty));
    final hasMistakes = ref.watch(
      trainingProvider.select((state) => state.reviews(TrainingKind.mistake).isNotEmpty),
    );
    final hasOwnGames = hasMistakes || ref.watch(ownAccuraciesProvider).length > 1;
    final begin = FilledButton(
      onPressed: () => context.go('/training/puzzles'),
      child: Text(l10n.solvePuzzles),
    );
    if (!hasBegun && !hasOwnGames) {
      return TrainingPage(
        title: l10n.progressTitle,
        child: TrainingMessage(l10n.noProgressYet, icon: Icons.show_chart, action: begin),
      );
    }
    return TrainingPage(
      title: l10n.progressTitle,
      width: PageWidth.full,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        children: [
          LayoutBuilder(
            builder: (context, constraints) {
              final isWide = columnsIn(context, constraints.maxWidth, minWidth: _minWidth) > 1;
              return TwoColumns(
                minWidth: _minWidth,
                left: [
                  if (hasBegun)
                    const _Rating()
                  else
                    ProgressPart(
                      children: [Text(l10n.noProgressYet), const SizedBox(height: 16), begin],
                    ),
                  if (isWide) const _Known(),
                ],
                right: [
                  if (hasBegun) const _Themes(),
                  // Below each other, what can be trained comes first.
                  if (!isWide) const _Known(),
                  if (hasOwnGames)
                    ProgressPart(
                      title: l10n.groupYourGames,
                      children: const [KnownMistakes(), GamesAccuracy()],
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The puzzle rating over time, how many puzzles were solved, and on how many days in a row.
class _Rating extends ConsumerWidget {
  const _Rating();

  /// More than this says nothing about today, and does not fit.
  static const _maxPoints = 200;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final state = ref.watch(trainingProvider);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final untilRating = state.puzzlesUntilRating;
    final hasRating = untilRating == 0;
    final (:solved, :count) = state.allPuzzles;
    // The large steps before that only look for the level, and say nothing about how it went.
    final values = [
      for (final puzzle in state.puzzles.skip(settlingPuzzles - 1))
        (at: puzzle.doneAt, value: puzzle.rating!.toDouble()),
    ];
    return ProgressPart(
      children: [
        LayoutBuilder(
          builder: (context, constraints) => Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.end,
            spacing: 16,
            children: [
              MergeSemantics(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(hasRating ? l10n.puzzleRatingLabel : l10n.solvedPuzzles, style: faint),
                    Text(
                      hasRating ? '${state.puzzleRating}' : l10n.solvedOf(solved, count),
                      style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              Column(
                // Below the rating with large text, and beside it otherwise.
                crossAxisAlignment: columnsIn(context, constraints.maxWidth, minWidth: 130) > 1
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  if (hasRating) Text(l10n.solvedOfAll(solved, count), style: faint),
                  if (state.daysInARow > 0)
                    Text(l10n.daysInARowCount(state.daysInARow), style: faint),
                ],
              ),
            ],
          ),
        ),
        // Puzzles of sets have no rating, so whoever only does those does not wait for one.
        if (!hasRating && state.puzzles.isNotEmpty) ...[
          const SizedBox(height: 8),
          Text(l10n.findingLevel(untilRating), style: faint),
        ],
        if (values.length > 1) ...[
          const SizedBox(height: 12),
          DatedChart(
            values.sublist(math.max(0, values.length - _maxPoints)),
            description: l10n.ratingChartDescription,
            minRange: 200,
          ),
        ],
      ],
    );
  }
}

/// What is worth practising, with the way to it, and what goes well.
class _Themes extends ConsumerWidget {
  const _Themes();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final themes = ref.watch(themeProgressProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ProgressPart(
          title: l10n.worthPractising,
          padding: 0,
          children: [
            if (themes.tried.isEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Text(l10n.worthPractisingLater),
              ),
            for (final result in themes.weakest)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: MergeSemantics(child: ThemeBar(result))),
                    const SizedBox(width: 16),
                    FilledButton.tonal(
                      onPressed: () => context.go(themeLocation(result.theme)),
                      child: Text(
                        l10n.trainTheme,
                        // There are several of them.
                        semanticsLabel: l10n.trainThisTheme(result.theme.label(l10n)),
                      ),
                    ),
                  ],
                ),
              ),
            AsButton(
              child: InkWell(
                onTap: () => context.go('$progressLocation/themes'),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Row(
                    children: [
                      Expanded(child: Text(l10n.allThemes)),
                      Icon(
                        Icons.chevron_right,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        if (themes.strongest.isNotEmpty)
          ProgressPart(
            title: l10n.goingWell,
            children: [Text(themes.strongest.map((it) => it.label(l10n)).join(', '))],
          ),
      ],
    );
  }
}

/// How much of what comes back the user knows by now. Nothing at all as long as nothing does.
class _Known extends ConsumerWidget {
  const _Known();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(trainingProvider);
    final positions = {
      for (final saved in ref.watch(savedRepertoiresProvider))
        for (final position in saved.repertoire.positions) position.item,
    };
    final spaced = ref.watch(spacedProvider);
    final woodpecker = ref.watch(woodpeckerProvider);
    final rows = [
      for (final (label, known, count) in [
        (
          l10n.repertoires,
          // What is not in a repertoire any more stays stored, in case it comes back.
          state
              .reviews(TrainingKind.repertoire)
              .where((it) => it.dueAt == null && positions.contains(it.item))
              .length,
          positions.length,
        ),
        for (final (label, kind) in [
          (l10n.openingsTitle, TrainingKind.opening),
          (l10n.trapsTitle, TrainingKind.trap),
        ])
          (label, state.known(kind), state.reviews(kind).length),
        (
          l10n.puzzleSets,
          spaced.fold<int>(0, (sum, set) => sum + set.known) +
              woodpecker.fold<int>(0, (sum, set) => sum + set.solvedLast),
          spaced.fold<int>(0, (sum, set) => sum + set.size) +
              woodpecker.fold<int>(0, (sum, set) => sum + set.size),
        ),
      ])
        if (count > 0) StatisticsRow(label, l10n.solvedOf(known, count)),
    ];
    return rows.isEmpty ? const SizedBox() : ProgressPart(title: l10n.knownItems, children: rows);
  }
}

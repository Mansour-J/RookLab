import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/form_dialog.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/solution.dart';

/// Lets the engine work out how to go on from the current position of [game]. Returns the game with the solution, or null
/// if there is nothing new.
Future<Game?> showSolutionDialog(BuildContext context, Game game) => showDialog<Game>(
  context: context,
  // A tap beside it would throw away what the engine has found so far.
  barrierDismissible: false,
  builder: (_) => _SolutionDialog(game),
);

class _SolutionDialog extends ConsumerStatefulWidget {
  const _SolutionDialog(this.game);

  final Game game;

  @override
  ConsumerState<_SolutionDialog> createState() => _SolutionDialogState();
}

class _SolutionDialogState extends ConsumerState<_SolutionDialog> {
  var _options = usualSolution;

  /// How many positions are done. Null before it begins.
  int? _count;

  /// Completes when the user wants no more than there is.
  var _stop = Completer<void>();

  /// Why there is no solution.
  String? _problem;

  Future<void> _solve() async {
    final l10n = AppLocalizations.of(context);
    setState(() {
      _count = 0;
      _problem = null;
    });
    final stop = _stop = Completer<void>();
    String? problem;
    try {
      final solved = await ref
          .read(solverProvider)
          .solve(
            widget.game,
            _options,
            onProgress: (count) {
              if (mounted) setState(() => _count = count);
            },
            stop: stop,
          );
      if (!mounted) return;
      if (!identical(solved.start, widget.game.start)) return Navigator.pop(context, solved);
      // Somebody who stops before there is anything wants to leave.
      if (stop.isCompleted) return Navigator.pop(context);
      problem = l10n.studySolutionNothing;
    } on MissingDownload {
      problem = l10n.needsStockfish;
    } on Exception {
      problem = l10n.engineFailed;
    }
    if (!mounted) return;
    setState(() {
      _count = null;
      _problem = problem;
    });
  }

  void _end() {
    if (!_stop.isCompleted) _stop.complete();
  }

  @override
  void dispose() {
    _end();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (:depth, :answers, :length) = _options;
    Widget choice<T>(
      String title,
      List<(T, String)> choices,
      T selected,
      void Function(T) onSelected,
    ) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(title, style: theme.textTheme.titleSmall),
        ChoiceBar<T>(
          choices: [for (final (value, label) in choices) (value: value, label: label, icon: null)],
          selected: selected,
          onSelected: (value) => setState(() => onSelected(value)),
        ),
      ],
    );
    final count = _count;
    return FormDialog(
      title: l10n.studySolution,
      fields: count != null
          ? [
              Semantics(liveRegion: true, child: Text(l10n.studySolutionWorking(count))),
              const ExcludeSemantics(child: LinearProgressIndicator()),
            ]
          : [
              Text(l10n.studySolutionHelp),
              choice(
                l10n.studySolutionDepth,
                [
                  (14, l10n.studySolutionQuick),
                  (usualSolution.depth, l10n.studySolutionNormal),
                  (24, l10n.studySolutionExact),
                ],
                depth,
                (depth) => _options = (depth: depth, answers: answers, length: length),
              ),
              choice(
                l10n.studySolutionAnswers,
                [
                  for (final count in [1, 2, 3]) (count, '$count'),
                ],
                answers,
                (answers) => _options = (depth: depth, answers: answers, length: length),
              ),
              choice(
                l10n.studySolutionLength,
                [
                  for (final moves in [2, 4, 6, 10]) (moves, '$moves'),
                ],
                length,
                (length) => _options = (depth: depth, answers: answers, length: length),
              ),
              if (_problem case final problem?)
                Semantics(
                  liveRegion: true,
                  child: Text(problem, style: TextStyle(color: theme.colorScheme.error)),
                ),
            ],
      actions: count != null
          ? [TextButton(onPressed: _end, child: Text(l10n.studySolutionStop))]
          : [
              TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
              FilledButton(
                onPressed: () => unawaited(_solve()),
                child: Text(l10n.studySolutionStart),
              ),
            ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/woodpecker_icon.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/training.dart';

/// Says how much there is to repeat today and what could follow, and starts with it.
class TodayCard extends ConsumerWidget {
  const TodayCard({super.key, this.part = DuePart.all});

  /// The same as on the page that it leads to.
  final DuePart part;

  /// What all that is [due] consists of.
  static String _kindsOf(List<Due> due, AppLocalizations l10n) => [
    for (final (count, inWords) in [
      (due.whereType<DueMistake>().length, l10n.dueMistakes),
      (due.whereType<DueOpening>().length, l10n.dueOpenings),
      (due.whereType<DuePosition>().length, l10n.duePositions),
      (due.whereType<DueTrap>().length, l10n.dueTraps),
      (due.whereType<DuePuzzle>().length, l10n.duePuzzles),
    ])
      if (count > 0) inWords(count),
  ].join(', ');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final due = ref.watch(duePartProvider(part));
    final (:fresh, :cycle) = ref.watch(waitingProvider(part));
    final days = ref.watch(trainingProvider.select((it) => it.daysInARow));
    void start() => context.go('/training/today');

    final thenCycle = cycle == null
        ? null
        : (
            icon: IconTheme(
              data: IconThemeData(size: 24, color: Accent.brick.of(context)),
              child: const WoodpeckerIcon(),
            ),
            text: l10n.thenCycle(cycle.name, cycle.currentNumber),
          );
    final content = switch (null) {
      _ when due.isNotEmpty => _Content(
        picture: (size) => _Board(due.first, size: size),
        title: l10n.dueCount(due.length),
        text: _kindsOf(due, l10n),
        next: fresh == null
            ? thenCycle
            : (
                icon: Icon(Icons.event_repeat, color: Accent.green.of(context)),
                text: l10n.thenNew(fresh.puzzles.length),
              ),
        onStart: start,
      ),
      _ when fresh != null => _Content(
        picture: (size) => _Board(DuePuzzle(fresh.set, fresh.puzzles.first), size: size),
        title: l10n.newPuzzles(fresh.puzzles.length),
        text: l10n.newPuzzlesOf(fresh.set.name),
        next: thenCycle,
        onStart: start,
      ),
      _ when cycle != null => _Content(
        // Its clock would not see somebody who thinks about the board here.
        picture: (_) => const AccentIcon.drawn(WoodpeckerIcon(), accent: Accent.brick, size: 64),
        title: l10n.setAndCycle(cycle.name, cycle.currentNumber),
        text: l10n.puzzlesDoneOf(cycle.open!.done, cycle.size),
        onStart: () => context.go('${setLocation(cycle.id)}/train'),
      ),
      _ => _Content(title: l10n.dueCount(0)),
    };
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [content, const Divider(), _ToProgress(days)],
      ),
    );
  }
}

/// What comes first, with the button that starts it.
class _Content extends StatelessWidget {
  const _Content({this.picture, required this.title, this.text, this.next, this.onStart});

  /// Beside the title, up to this large.
  final Widget Function(double size)? picture;

  final String title;
  final String? text;

  /// What could follow, for whoever wants it.
  final ({Widget icon, String text})? next;

  /// Null if there is nothing to start. Then there are always more puzzles.
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.colorScheme.onSurfaceVariant;
    final button = onStart == null
        ? FilledButton.icon(
            onPressed: () => context.go('/training/puzzles'),
            icon: const Icon(Icons.extension_outlined),
            label: Text(l10n.solvePuzzles),
          )
        : FilledButton.icon(
            onPressed: onStart,
            icon: const Icon(Icons.play_arrow),
            label: Text(l10n.startTraining),
          );
    final after = switch (next) {
      null => null,
      (:final icon, :final text) => Row(
        children: [
          icon,
          const SizedBox(width: 12),
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: text, style: theme.textTheme.titleSmall),
                  TextSpan(
                    text: ' ${l10n.ifYouWant}',
                    style: theme.textTheme.bodyMedium?.copyWith(color: faint),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    };
    List<Widget> texts({required bool isLarge}) => [
      Text(title, style: isLarge ? theme.textTheme.headlineSmall : theme.textTheme.titleLarge),
      if (text case final text?) ...[
        const SizedBox(height: 2),
        Text(text, style: theme.textTheme.bodyMedium?.copyWith(color: faint)),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.all(16),
      child: LayoutBuilder(
        builder: (context, constraints) =>
            columnsIn(context, constraints.maxWidth, minWidth: 280) > 1
            ? Row(
                children: [
                  if (picture case final picture?) ...[picture(144), const SizedBox(width: 20)],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        ...texts(isLarge: true),
                        if (after != null) ...[const SizedBox(height: 12), after],
                      ],
                    ),
                  ),
                  const SizedBox(width: 20),
                  ConstrainedBox(constraints: const BoxConstraints(minWidth: 180), child: button),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (picture case final picture?) ...[picture(88), const SizedBox(width: 16)],
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: texts(isLarge: false),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  button,
                  if (after != null) ...[const SizedBox(height: 12), after],
                ],
              ),
      ),
    );
  }
}

/// The board with which something begins. It has its place from the start, so that nothing moves when it is there.
class _Board extends ConsumerWidget {
  const _Board(this.due, {required this.size});

  final Due due;
  final double size;

  @override
  Widget build(BuildContext context, WidgetRef ref) => SizedBox.square(
    dimension: size,
    child: switch (ref.watch(firstBoardProvider(due)).value) {
      (:final fen, :final lastMove, :final side) => MiniBoard(
        fen: fen,
        lastMove: lastMove,
        orientation: side,
        size: size,
      ),
      null => DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerHigh,
          borderRadius: const BorderRadius.all(Radius.circular(6)),
        ),
      ),
    },
  );
}

/// Leads to what the user has done so far.
class _ToProgress extends StatelessWidget {
  const _ToProgress(this.days);

  /// How many in a row they have trained.
  final int days;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AsButton(
      child: InkWell(
        onTap: () => context.go('/training/progress'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(Icons.show_chart, size: 20, color: Accent.plum.of(context)),
              const SizedBox(width: 12),
              Expanded(child: Text(days == 0 ? l10n.progressTitle : l10n.daysInARowCount(days))),
              Icon(Icons.chevron_right, color: Theme.of(context).colorScheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

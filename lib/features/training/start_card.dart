import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/due.dart';

/// What comes first, with the button that starts it.
class StartCard extends StatelessWidget {
  const StartCard({
    super.key,
    this.picture,
    required this.title,
    this.text,
    this.next,
    this.onStart,
  });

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
    return Card(
      child: Padding(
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
                        if (picture case final picture?) ...[
                          picture(88),
                          const SizedBox(width: 16),
                        ],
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
      ),
    );
  }
}

/// The board with which something begins. It has its place from the start, so that nothing moves when it is there.
class DueBoard extends ConsumerWidget {
  const DueBoard(this.due, {super.key, required this.size});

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

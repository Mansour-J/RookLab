import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/evaluation.dart';
import 'package:rooklab/features/board/analysis.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';
import 'package:rooklab/notation/score_tile.dart';
import 'package:rooklab/notation/score_words.dart';

/// The lines that the engine expects, and what it thinks of the position.
///
/// The best line comes first, because that is what is left of the panel when there is little room. The
/// panel is as high as it will be from the start, so that nothing moves while the engine thinks.
class EnginePanel extends ConsumerWidget {
  const EnginePanel({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final Analysis(:task, :evaluation, :hasFailed, :engineName) = ref.watch(analysisProvider);
    if (task == null) return _Message(l10n.gameIsOver);
    if (task.isImpossible) return _Message(l10n.tooManyPiecesForEngine);
    if (hasFailed) {
      final isMissing = !ref.watch(isReadyProvider(Download.stockfish));
      return _Message(
        isMissing ? l10n.needsStockfish : l10n.engineFailed,
        action: TextButton(
          onPressed: ref.read(analysisProvider.notifier).tryAgain,
          child: Text(isMissing ? l10n.download : l10n.tryAgain),
        ),
      );
    }

    final theme = Theme.of(context);
    final height = MediaQuery.textScalerOf(context).scale(context.hasMouse ? 32 : 40);
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < task.expectedLines; i++)
            SizedBox(
              height: height,
              // An engine may compare fewer moves than it is asked for.
              child: switch (evaluation?.lines.elementAtOrNull(i)) {
                final line? => _Line(line, position: task.position),
                null => null,
              },
            ),
          const _Summary(),
          if (engineName != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                engineName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    child: Row(
      children: [
        Expanded(child: Text(text)),
        ?action,
      ],
    ),
  );
}

/// The score of a line and its moves, which can be scrolled sideways.
class _Line extends ConsumerWidget {
  const _Line(this.line, {required this.position});

  final EngineLine line;
  final Position position;

  /// Beyond this an engine is only guessing.
  static const _maxMoves = 16;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final game = line.moves.take(_maxMoves).fold(Game(position), (game, move) => game.play(move));
    return Row(
      children: [
        const SizedBox(width: 12),
        ScoreTile(line.score),
        const SizedBox(width: 4),
        Expanded(
          child: ListView.builder(
            // Starts at the beginning again when another move becomes the best.
            key: ValueKey(line.moves.first),
            scrollDirection: Axis.horizontal,
            itemCount: game.moves.length,
            itemBuilder: (context, index) => _LineMove(
              game.moves[index],
              hasNumber: index == 0 || game.moves[index].side == Side.white,
              onTap: () => ref.read(boardControllerProvider.notifier).playAll([
                for (final node in game.moves.take(index + 1)) node.move,
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

/// A move that has not been played. Tapping it plays the line up to there.
class _LineMove extends StatelessWidget {
  const _LineMove(this.node, {required this.hasNumber, required this.onTap});

  final MoveNode node;
  final bool hasNumber;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      link: true,
      child: InkWell(
        borderRadius: const BorderRadius.all(Radius.circular(6)),
        // As in the move list, the Tab key would have to pass all of them.
        canRequestFocus: false,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          child: Center(
            child: Text(
              hasNumber ? node.numberedFigurine : node.figurine,
              semanticsLabel: node.inFullWords(AppLocalizations.of(context)),
              softWrap: false,
              style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurface),
            ),
          ),
        ),
      ),
    );
  }
}

/// Who is better, how far the engine has looked, and whether it should look further.
class _Summary extends ConsumerWidget {
  const _Summary();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final Analysis(:evaluation, :isThinking) = ref.watch(analysisProvider);
    final controller = ref.read(analysisProvider.notifier);
    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              evaluation?.best.score.inWords(l10n) ?? l10n.engineIsThinking,
              style: style,
            ),
          ),
          if (evaluation != null) Text(l10n.depthNumber(evaluation.depth), style: style),
          IconButton(
            onPressed: evaluation == null
                ? null
                : isThinking
                ? controller.stop
                : controller.lookFurther,
            tooltip: isThinking ? l10n.stopThinking : l10n.lookFurther,
            iconSize: 20,
            icon: Icon(isThinking ? Icons.stop_circle_outlined : Icons.keyboard_double_arrow_right),
          ),
        ],
      ),
    );
  }
}

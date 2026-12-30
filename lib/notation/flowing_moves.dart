import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';

/// The main line of a game as running text, which needs far less height than a table.
class FlowingMoves extends StatefulWidget {
  const FlowingMoves({super.key, required this.game, required this.onOpen}) : isOneLine = false;

  /// All in one line that can be moved sideways. It keeps the current move in sight, so there are the latest moves
  /// during a game.
  const FlowingMoves.inOneLine({super.key, required this.game, required this.onOpen})
    : isOneLine = true;

  /// How high the line is, with room for a finger.
  static const lineHeight = 48.0;

  final Game game;
  final ValueChanged<MoveNode> onOpen;
  final bool isOneLine;

  @override
  State<FlowingMoves> createState() => _FlowingMovesState();
}

class _FlowingMovesState extends State<FlowingMoves> {
  final _current = GlobalKey();

  @override
  void initState() {
    super.initState();
    _showCurrentMove();
  }

  @override
  void didUpdateWidget(FlowingMoves old) {
    super.didUpdateWidget(old);
    if (!identical(widget.game.current, old.game.current)) _showCurrentMove();
  }

  void _showCurrentMove() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (_current.currentContext case final context? when context.mounted) {
      Scrollable.ensureVisible(context, alignment: 0.5, duration: Motion.of(context, Motion.quick));
    }
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final moves = widget.game.toEnd().moves;
    const radius = BorderRadius.all(Radius.circular(8));
    final items = [
      for (final (index, node) in moves.indexed)
        Builder(
          builder: (context) {
            final isCurrent = identical(widget.game.current, node);
            return Semantics(
              key: isCurrent ? _current : null,
              container: true,
              selected: isCurrent,
              link: true,
              child: Material(
                type: isCurrent ? MaterialType.canvas : MaterialType.transparency,
                color: isCurrent ? colors.tertiaryContainer : null,
                borderRadius: radius,
                child: InkWell(
                  borderRadius: radius,
                  canRequestFocus: false,
                  onTap: () => widget.onOpen(node),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: Text(
                      index == 0 || node.number != moves[index - 1].number
                          ? node.numberedFigurine
                          : node.figurine,
                      semanticsLabel: node.inFullWords(l10n),
                      style: theme.textTheme.bodyLarge?.copyWith(
                        color: isCurrent ? colors.onTertiaryContainer : colors.onSurface,
                      ),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
    ];
    if (widget.isOneLine) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(children: items),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(children: items),
      ),
    );
  }
}

import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/notation/position_words.dart';

/// The button that leads on. Enter does the same.
typedef MainButton = ({String label, VoidCallback onPressed});

/// A page with a board on which the user has to find a move.
class ExerciseLayout extends StatelessWidget {
  const ExerciseLayout({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    required this.closeLabel,
    required this.onClose,
    required this.game,
    this.arrow,
    this.marks = BoardMarks.none,
    required this.orientation,
    required this.onMove,
    required this.children,
    this.buttons = const [],
    this.mainButton,
    this.keys = const [],
  });

  final String title;
  final String? subtitle;

  /// At the end of the line with the title.
  final Widget? action;

  final String closeLabel;
  final VoidCallback onClose;

  final Game game;

  /// A move to show on the board.
  final Move? arrow;

  /// Not in exercises for which they would give the answer away.
  final BoardMarks marks;

  final Side orientation;

  /// Null while it is not up to the user to move.
  final ValueChanged<Move>? onMove;

  /// What to do, and how it went.
  final List<Widget> children;

  /// What else can be done.
  final List<Widget> buttons;

  /// Comes after the [buttons]. Null as long as the move is all that leads on.
  final MainButton? mainButton;

  /// What else can be done with the keyboard.
  final List<PageKey> keys;

  /// Room for the question and a line or two about it.
  static const _minTextHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;
    final page = Scaffold(
      body: SafeArea(
        child: Padding(
          padding: switch (WindowSize.forWidth(shortestSide)) {
            _ when fillsWidth => EdgeInsets.zero,
            WindowSize.compact => const EdgeInsets.all(8),
            _ => const EdgeInsets.all(24),
          },
          child: BoardLayout(
            header: Padding(
              padding: const EdgeInsets.all(4),
              child: LayoutBuilder(
                builder: (context, constraints) => Row(
                  children: [
                    IconButton(
                      onPressed: onClose,
                      tooltip: closeLabel,
                      icon: const Icon(Icons.close),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleSmall,
                          ),
                          if (subtitle case final subtitle?)
                            Text(
                              subtitle,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (action case final action?)
                      ConstrainedBox(
                        // Large text must not take the room of the title.
                        constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
                        child: action,
                      ),
                  ],
                ),
              ),
            ),
            board: BoardView(
              position: game.position,
              lastMove: game.moves.lastOrNull?.onBoard,
              arrow: arrow,
              marks: marks,
              orientation: orientation,
              borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
              semanticLabel: l10n.boardDescription(
                game.status.headline(l10n),
                game.position.board.inWords(l10n),
              ),
              onMove: onMove,
            ),
            controls: ConstrainedBox(
              // As high as with a button, so that nothing moves when there is none.
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  spacing: 8,
                  children: [
                    ...buttons,
                    if (mainButton case (:final label, :final onPressed))
                      Tooltip(
                        message: context.hasMouse ? withKey(context, label, Keys.goOn) : '',
                        excludeFromSemantics: true,
                        child: FilledButton(onPressed: onPressed, child: Text(label)),
                      ),
                  ],
                ),
              ),
            ),
            moves: ListView(padding: const EdgeInsets.all(16), children: children),
            minMovesHeight: _minTextHeight,
          ),
        ),
      ),
    );
    return PageShortcuts(
      keys: [
        if (mainButton case (:final label, :final onPressed))
          PageKey(const [Keys.goOn], label, onPressed),
        ...keys,
      ],
      child: page,
    );
  }
}

/// A short text that says how it stands, with a sign in front of it. Screen readers read it out when it
/// changes.
class ExerciseMessage extends StatelessWidget {
  const ExerciseMessage({
    super.key,
    required this.icon,
    required this.color,
    required this.text,
    this.detail,
    this.semanticLabel,
  });

  final IconData icon;
  final Color color;
  final String text;
  final String? detail;

  /// For when the text has moves in it, which are better read out in words.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    liveRegion: true,
    label: semanticLabel,
    excludeSemantics: semanticLabel != null,
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(text, style: Theme.of(context).textTheme.titleMedium),
              if (detail case final detail?) Text(detail),
            ],
          ),
        ),
      ],
    ),
  );
}

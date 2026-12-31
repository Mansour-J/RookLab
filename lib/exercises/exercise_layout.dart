import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Move, Side;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/design/double_tap.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/exercise_room.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/notation/position_words.dart';

/// The button that leads on. Enter does the same.
typedef MainButton = ({String label, VoidCallback onPressed});

/// What can be done instead of finding the move, such as asking for a hint.
class HelpButton {
  const HelpButton(
    this.label, {
    this.icon,
    this.detail,
    required this.onPressed,
    this.isPaused = false,
  });

  final String label;
  final IconData? icon;

  /// What it costs, if somebody should know that before.
  final String? detail;

  final VoidCallback? onPressed;

  /// Whether it can be pressed in a moment, once the other side has moved. It does not turn grey for that, because it
  /// would flicker with every move. Whoever taps it now gets what they want then.
  final bool isPaused;
}

/// A page with a board on which the user has to find a move.
///
/// The question comes right below the board, and the button is at the bottom, where the thumb is. Beside the board, the
/// button follows the question, and the space at the bottom says how far the user is. The button never moves while an
/// exercise is open, whatever there is to read by then.
class ExerciseLayout extends StatefulWidget {
  const ExerciseLayout({
    super.key,
    required this.title,
    this.subtitle,
    this.progress,
    this.action,
    required this.closeLabel,
    required this.onClose,
    required this.game,
    this.arrow,
    this.marks = BoardMarks.none,
    required this.orientation,
    required this.onMove,
    required this.question,
    this.details = const [],
    this.helpButton,
    this.mainButton,
    this.keys = const [],
  });

  final String title;
  final String? subtitle;

  /// How far the user is, if that is known.
  final ExerciseProgress? progress;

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

  /// What to do, and how it went, in a few lines.
  final List<Widget> question;

  /// What else there is to read, which can be long. Beside the board, this comes below the buttons.
  final List<Widget> details;

  final HelpButton? helpButton;

  /// Null as long as the move is all that leads on.
  final MainButton? mainButton;

  /// What else can be done with the keyboard.
  final List<PageKey> keys;

  @override
  State<ExerciseLayout> createState() => _ExerciseLayoutState();
}

class _ExerciseLayoutState extends State<ExerciseLayout> {
  final _place = _ButtonPlace();
  ExerciseRoom? _room;

  /// Room for the question and a line or two about it.
  static const _minTextHeight = 120.0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _room = ExerciseRoom.of(context)
      ?..onChanged(
        this,
        // Neither behind another page nor in another part of the app.
        isOpen: TickerMode.valuesOf(context).enabled && (ModalRoute.isCurrentOf(context) ?? true),
      );
  }

  @override
  void dispose() {
    _room?.onChanged(this, isOpen: false);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final ExerciseLayout(:game, :progress, :helpButton, :mainButton) = widget;
    final Size(:width, :shortestSide) = MediaQuery.sizeOf(context);
    final fillsWidth = WindowSize.forWidth(width) == WindowSize.compact;
    final hasButtons = helpButton != null || mainButton != null;
    Widget words({required bool isBeside}) => _Words(
      isBeside: isBeside,
      question: [
        ...widget.question,
        // Beside the board, it is at the bottom all the time. A puzzle counts as missed before it is done.
        if (!isBeside && helpButton == null && (progress?.isOver ?? false))
          if (progress!.summary(l10n) case final summary?) ...[
            const SizedBox(height: 4),
            Text(
              summary,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
          ],
      ],
      details: widget.details,
      progress: isBeside ? progress : null,
      help: helpButton,
      main: mainButton,
      place: _place,
    );

    final page = Scaffold(
      body: SafeArea(
        child: Padding(
          padding: switch (WindowSize.forWidth(shortestSide)) {
            _ when fillsWidth => EdgeInsets.zero,
            WindowSize.compact => const EdgeInsets.all(8),
            _ => const EdgeInsets.all(24),
          },
          child: BoardLayout(
            header: _Header(widget),
            board: BoardView(
              position: game.position,
              lastMove: game.moves.lastOrNull?.onBoard,
              arrow: widget.arrow,
              marks: widget.marks,
              orientation: widget.orientation,
              borderRadius: BorderRadius.circular(fillsWidth ? 0 : 4),
              semanticLabel: l10n.boardDescription(
                game.status.headline(l10n),
                game.position.board.inWords(l10n),
              ),
              onMove: widget.onMove,
            ),
            moves: words(isBeside: true),
            movesBelow: words(isBeside: false),
            // The buttons are not between the board and the question.
            controlsHeight: 0,
            minMovesHeight:
                _minTextHeight + (hasButtons ? _Buttons.heightOf(context) : _Buttons._minHeight),
          ),
        ),
      ),
    );
    return PageShortcuts(
      keys: [
        if (mainButton case (:final label, :final onPressed))
          PageKey(const [Keys.goOn], label, onPressed),
        ...widget.keys,
      ],
      child: page,
    );
  }
}

/// The way out, what this is, and how far the user is.
class _Header extends StatelessWidget {
  const _Header(this.page);

  final ExerciseLayout page;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ExerciseLayout(:title, :subtitle, :action) = page;
    // Beside the board, there is a place for it at the bottom.
    final progress = BoardPlace.of(context)!.isBeside ? null : page.progress;
    final number = progress?.label(AppLocalizations.of(context));
    final faint = theme.colorScheme.onSurfaceVariant;
    final secondLine = [if (action != null) ?number, ?subtitle].join(' · ');
    final end =
        action ??
        (number == null
            ? null
            : Padding(
                padding: const EdgeInsetsDirectional.only(start: 8, end: 12),
                child: Text(number, style: theme.textTheme.titleSmall?.copyWith(color: faint)),
              ));
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(4),
          child: LayoutBuilder(
            builder: (context, constraints) => Row(
              children: [
                IconButton(
                  onPressed: page.onClose,
                  tooltip: page.closeLabel,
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
                      if (secondLine.isNotEmpty)
                        Text(
                          secondLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(color: faint),
                        ),
                    ],
                  ),
                ),
                if (end != null)
                  ConstrainedBox(
                    // Large text must not take the room of the title.
                    constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.6),
                    child: end,
                  ),
              ],
            ),
          ),
        ),
        if (progress != null)
          // The number says the same.
          ExcludeSemantics(child: LinearProgressIndicator(value: progress.value, minHeight: 3)),
      ],
    );
  }
}

/// How far down the buttons are in the panel beside the board. When there is less to read than before, they stay where
/// they are, because the user may be about to tap one.
class _ButtonPlace {
  Object? _shape;
  double _top = 0;

  /// The place below a question that is [height] high. For another [shape] of the panel or the text it begins anew.
  double below(double height, {required Object shape}) {
    if (shape != _shape) {
      _shape = shape;
      _top = 0;
    }
    return _top = math.max(_top, height);
  }
}

/// The question, the buttons and everything else that there is to read.
class _Words extends StatelessWidget {
  const _Words({
    required this.isBeside,
    required this.question,
    required this.details,
    required this.progress,
    required this.help,
    required this.main,
    required this.place,
  });

  final bool isBeside;
  final List<Widget> question;
  final List<Widget> details;
  final ExerciseProgress? progress;
  final HelpButton? help;
  final MainButton? main;
  final _ButtonPlace place;

  /// What a panel needs for the buttons to follow the question. In a lower one, they would leave no room to read
  /// anything, so there they are at the bottom too.
  static const _minHeightToFollow = 300.0;

  /// Room for a question and what is said about it, with two lines for each. Most need less, so that the buttons are
  /// always in the same place.
  static const _usualQuestionHeight = 112.0;

  @override
  Widget build(BuildContext context) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final hasButtons = help != null || main != null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final follows =
            isBeside && hasButtons && constraints.maxHeight >= _minHeightToFollow * scale;
        final questionText = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: question,
        );
        return CustomMultiChildLayout(
          delegate: _WordsDelegate(
            follows: follows,
            minQuestionHeight: _usualQuestionHeight * scale,
            place: place,
            scale: scale,
          ),
          children: [
            if (hasButtons)
              LayoutId(
                id: _Part.buttons,
                child: SingleChildScrollView(
                  child: _Buttons(help: help, main: main, areAtBottom: !follows),
                ),
              ),
            if (follows)
              LayoutId(
                id: _Part.question,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                  child: questionText,
                ),
              ),
            LayoutId(
              id: _Part.text,
              child: _Text(
                padding: EdgeInsets.fromLTRB(16, follows ? 4 : 12, 16, 12),
                end: progress == null ? null : ExerciseProgressPanel(progress!),
                children: [
                  if (!follows) questionText,
                  if (!follows && details.isNotEmpty) const SizedBox(height: 12),
                  ...details,
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

/// Text that scrolls if it is long. The [end] is at the bottom if it is short.
class _Text extends StatelessWidget {
  const _Text({required this.padding, required this.end, required this.children});

  final EdgeInsets padding;
  final Widget? end;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SingleChildScrollView(
      padding: padding,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: math.max(0, constraints.maxHeight - padding.vertical),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
            if (end case final end?) Padding(padding: const EdgeInsets.only(top: 16), child: end),
          ],
        ),
      ),
    ),
  );
}

enum _Part { question, buttons, text }

class _WordsDelegate extends MultiChildLayoutDelegate {
  _WordsDelegate({
    required this.follows,
    required this.minQuestionHeight,
    required this.place,
    required this.scale,
  });

  /// Whether the buttons follow the question, and are not at the bottom.
  final bool follows;
  final double minQuestionHeight;
  final _ButtonPlace place;
  final double scale;

  @override
  void performLayout(Size size) {
    final Size(:width, :height) = size;
    BoxConstraints upTo(double height) =>
        BoxConstraints(minWidth: width, maxWidth: width, maxHeight: height);
    final buttons = hasChild(_Part.buttons) ? layoutChild(_Part.buttons, upTo(height)).height : 0.0;
    final room = height - buttons;
    var top = room;
    if (follows) {
      final question = layoutChild(_Part.question, upTo(room)).height;
      positionChild(_Part.question, Offset.zero);
      top = math.min(
        room,
        place.below(math.max(question, minQuestionHeight), shape: (width, scale)),
      );
    }
    if (hasChild(_Part.buttons)) positionChild(_Part.buttons, Offset(0, top));
    final text = follows
        ? Rect.fromLTRB(0, top + buttons, width, height)
        : Rect.fromLTRB(0, 0, width, room);
    layoutChild(_Part.text, BoxConstraints.tight(text.size));
    positionChild(_Part.text, text.topLeft);
  }

  @override
  bool shouldRelayout(_WordsDelegate old) =>
      old.follows != follows ||
      old.minQuestionHeight != minQuestionHeight ||
      old.place != place ||
      old.scale != scale;
}

/// One or two buttons, as wide as they can be. The main one is at the end of the line. If there is no room for both on a
/// line, it is where a single button would be, so that it does not move when the other one goes.
class _Buttons extends StatefulWidget {
  const _Buttons({required this.help, required this.main, required this.areAtBottom});

  final HelpButton? help;
  final MainButton? main;

  /// Whether they are at the bottom of the page, and not below the question.
  final bool areAtBottom;

  static const _minHeight = 52.0;
  static const _padding = EdgeInsets.symmetric(horizontal: 12, vertical: 8);

  /// The space above and below.
  static const _space = 20.0;

  /// What a button needs with its text on one line, before the text gets larger.
  static const _comfortableWidth = 152.0;

  /// About how high they are with the space around them, with the most that a button usually says.
  static double heightOf(BuildContext context) =>
      _space + math.max(_minHeight, MediaQuery.textScalerOf(context).scale(36) + _padding.vertical);

  @override
  State<_Buttons> createState() => _ButtonsState();
}

class _ButtonsState extends State<_Buttons> {
  /// "Hint" turns into "Show the answer", and that into "Next". Nobody should go through all three by accident.
  final _guard = DoubleTapGuard()..begin();

  /// Whether the user has tapped the [HelpButton] while it was paused.
  bool _isAsked = false;

  @override
  void didUpdateWidget(_Buttons old) {
    super.didUpdateWidget(old);
    if (_isAsked && !(widget.help?.isPaused ?? false)) {
      _isAsked = false;
      // It can be another button by now, or none.
      if (old.help?.label == widget.help?.label) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) widget.help?.onPressed?.call();
        });
      }
    }
    if (old.main?.label != widget.main?.label || old.help?.label != widget.help?.label) {
      _guard.begin();
    }
  }

  @override
  void dispose() {
    _guard.dispose();
    super.dispose();
  }

  VoidCallback? _guarded(VoidCallback? action) => action == null ? null : () => _guard.run(action);

  @override
  Widget build(BuildContext context) {
    final buttons = [
      if (widget.help case final help?) _help(help),
      if (widget.main case (:final label, :final onPressed))
        Tooltip(
          message: context.hasMouse ? withKey(context, label, Keys.goOn) : '',
          excludeFromSemantics: true,
          child: FilledButton(
            onPressed: _guarded(onPressed),
            style: _style,
            child: Text(label, textAlign: TextAlign.center),
          ),
        ),
    ];
    return Padding(
      padding: widget.areAtBottom
          ? const EdgeInsets.fromLTRB(16, 4, 16, _Buttons._space - 4)
          : const EdgeInsets.fromLTRB(16, 12, 16, _Buttons._space - 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = MediaQuery.textScalerOf(context).scale(_Buttons._comfortableWidth);
          return constraints.maxWidth < buttons.length * width
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: widget.areAtBottom ? buttons : buttons.reversed.toList(),
                )
              : Row(spacing: 8, children: [for (final button in buttons) Expanded(child: button)]);
        },
      ),
    );
  }

  static const _style = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(64, _Buttons._minHeight)),
    padding: WidgetStatePropertyAll(_Buttons._padding),
  );

  Widget _help(HelpButton button) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return FilledButton.tonal(
      onPressed: _guarded(button.isPaused ? () => _isAsked = true : button.onPressed),
      style: _style,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (button.icon case final icon?) ...[Icon(icon, size: 20), const SizedBox(width: 8)],
          Flexible(
            child: button.detail == null
                ? Text(button.label, textAlign: TextAlign.center)
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(button.label),
                      Text(
                        button.detail!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Leads on from the text of an exercise, in line with it.
class ExerciseLink extends StatelessWidget {
  const ExerciseLink(
    this.label, {
    super.key,
    this.icon,
    this.tooltip = '',
    required this.onPressed,
  });

  final String label;
  final IconData? icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: Tooltip(
      message: tooltip,
      child: TextButton.icon(
        onPressed: onPressed,
        style: const ButtonStyle(padding: WidgetStatePropertyAll(EdgeInsets.zero)),
        icon: icon == null ? null : Icon(icon),
        label: Text(label),
      ),
    ),
  );
}

/// A short text that asks for a move, or says how it stands with a sign in front of it. Screen readers read it out when
/// it changes.
class ExerciseMessage extends StatelessWidget {
  const ExerciseMessage({
    super.key,
    this.icon,
    this.color,
    required this.text,
    this.detail,
    this.semanticLabel,
  });

  final IconData? icon;
  final Color? color;
  final String text;
  final String? detail;

  /// For when the text has moves in it, which are better read out in words.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium!;
    final lineHeight = MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    return Semantics(
      container: true,
      liveRegion: true,
      label: semanticLabel,
      excludeSemantics: semanticLabel != null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon case final icon?) ...[
            // Level with the first line, however large the text is.
            SizedBox(
              height: math.max(24, lineHeight),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 10),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: style),
                if (detail case final detail?) Text(detail),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

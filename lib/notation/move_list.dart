import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/notation/move_list_items.dart';
import 'package:rooklab/notation/move_words.dart';

/// All moves of a game, to read and to jump to.
class MoveList extends StatefulWidget {
  const MoveList({
    super.key,
    required this.game,
    required this.onOpen,
    this.placeholder,
    this.isCompact = false,
    this.aboutCurrentMove,
  });

  final Game game;

  /// Called with the move at which the user wants to open the game.
  final ValueChanged<MoveNode> onOpen;

  /// Shown instead of a game of which nothing is known.
  final Widget? placeholder;

  /// Fits more moves into a small place: the rows are lower, and it does not say who plays.
  final bool isCompact;

  /// Shown below the current move, as long as that is in the main line.
  final Widget? aboutCurrentMove;

  @override
  State<MoveList> createState() => _MoveListState();
}

class _MoveListState extends State<MoveList> {
  late var _items = moveListItems(widget.game.start);
  final _scroll = ScrollController();
  final _listKey = GlobalKey();
  final _currentKey = GlobalKey();
  double? _height;

  @override
  void initState() {
    super.initState();
    _showCurrentMove();
  }

  @override
  void didUpdateWidget(MoveList old) {
    super.didUpdateWidget(old);
    if (!identical(widget.game.start, old.game.start)) _items = moveListItems(widget.game.start);
    if (!identical(widget.game.current, old.game.current)) _showCurrentMove();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Scrolls until the current move is in sight.
  ///
  /// The list only builds the items around what is visible, and nobody knows how high the others are.
  /// So if the move is not among them, this goes to where it is likely to be and looks again.
  void _showCurrentMove({int attempts = 5}) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted || !_scroll.hasClients) return;
        final node = widget.game.current;
        final position = _scroll.position;
        if (node is! MoveNode) {
          _scrollTo(position.minScrollExtent);
        } else if ((_currentKey.currentContext ?? _MoveKey(this, node).currentContext)
                ?.findRenderObject()
            case final button?) {
          final viewport = RenderAbstractViewport.of(button);
          final highest = viewport.getOffsetToReveal(button, 0);
          final lowest = viewport.getOffsetToReveal(button, 1).offset;
          // Keeps what is next to the move visible as well, if there is room for it.
          final margin = math.min(highest.rect.height, (highest.offset - lowest).abs() / 2);
          if (lowest > highest.offset) {
            _scrollTo(highest.offset);
          } else {
            _scrollTo(position.pixels.clamp(lowest + margin, highest.offset - margin));
          }
        } else if (attempts > 0) {
          position.jumpTo(_estimatedOffsetOf(node, position));
          _showCurrentMove(attempts: attempts - 1);
        }
      })
      ..ensureVisualUpdate();
  }

  void _scrollTo(double offset) {
    final position = _scroll.position;
    final target = offset.clamp(position.minScrollExtent, position.maxScrollExtent);
    if ((target - position.pixels).abs() < 1) return;
    final duration = Motion.of(context, Motion.quick);
    if (duration == Duration.zero) {
      position.jumpTo(target);
    } else {
      position.animateTo(target, duration: duration, curve: Curves.easeOut);
    }
  }

  /// The offset that has [node] in the middle, if all items are as high as those that are built.
  double _estimatedOffsetOf(MoveNode node, ScrollPosition position) {
    final list = _listKey.currentContext!.findRenderObject()! as RenderSliverMultiBoxAdaptor;
    final RenderSliverMultiBoxAdaptor(:firstChild, :lastChild) = list;
    if (firstChild == null || lastChild == null) return position.pixels;

    final index = _items.indexWhere((item) => item.contains(node));
    final firstIndex = list.indexOf(firstChild);
    final start = list.childScrollOffset(firstChild)!;
    final end = list.childScrollOffset(lastChild)! + lastChild.size.height;
    final height = (end - start) / (list.indexOf(lastChild) - firstIndex + 1);
    final offset =
        list.constraints.precedingScrollExtent + start + (index - firstIndex + 0.5) * height;
    return (offset - position.viewportDimension / 2).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
  }

  /// Turning a phone or resizing a window can leave the current move out of sight.
  bool _onMetricsChanged(ScrollMetricsNotification notification) {
    final height = notification.metrics.viewportDimension;
    if (_height != null && _height != height) _showCurrentMove();
    _height = height;
    return false;
  }

  bool _hasMoreAbout(MoveRow row) {
    final current = widget.game.current;
    return widget.aboutCurrentMove != null && current is MoveNode && row.contains(current);
  }

  @override
  Widget build(BuildContext context) {
    final Game(:tags, :result) = widget.game;
    final hasTitle = !widget.isCompact && (tags.players != null || tags.occasion != null);
    if (_items.isEmpty && !hasTitle) return widget.placeholder ?? const SizedBox();

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetricsChanged,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(child: hasTitle ? _GameTitle(tags) : const SizedBox(height: 4)),
          SliverList.builder(
            key: _listKey,
            itemCount: _items.length,
            itemBuilder: (context, index) => switch (_items[index]) {
              final MoveRow row when _hasMoreAbout(row) => Column(
                key: _currentKey,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Row(row, list: this),
                  widget.aboutCurrentMove!,
                ],
              ),
              final MoveRow row => _Row(row, list: this),
              final CommentItem comment => _Comment(comment.text),
              final VariationItem variation => _Variation(variation.parts, list: this),
            },
          ),
          SliverToBoxAdapter(child: result == '*' ? const SizedBox(height: 4) : _Result(result)),
        ],
      ),
    );
  }
}

extension on MoveListItem {
  bool contains(MoveNode node) => switch (this) {
    MoveRow(:final white, :final black) => identical(white, node) || identical(black, node),
    VariationItem(:final parts) => parts.any(
      (part) => part is VariationMove && identical(part.node, node),
    ),
    CommentItem() => false,
  };
}

/// Who played, and where and when.
class _GameTitle extends StatelessWidget {
  const _GameTitle(this.tags);

  final Map<String, String> tags;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (tags.players case final players?) Text(players, style: theme.textTheme.titleSmall),
            if (tags.occasion case final occasion?)
              Text(
                occasion,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Result extends StatelessWidget {
  const _Result(this.result);

  /// As in PGN.
  final String result;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
    child: Text(
      // Set like a score, and not like a sum.
      result.replaceAll('1/2', '½').replaceAll('-', '–'),
      style: Theme.of(context).textTheme.titleSmall,
      textAlign: TextAlign.center,
    ),
  );
}

class _Row extends StatelessWidget {
  const _Row(this.row, {required this.list});

  final MoveRow row;
  final _MoveListState list;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final MoveRow(:number, :white, :black) = row;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Row(
        children: [
          // The moves tell their number themselves.
          ExcludeSemantics(
            child: Container(
              width: MediaQuery.textScalerOf(context).scale(44),
              padding: const EdgeInsets.only(right: 8),
              alignment: Alignment.centerRight,
              child: Text('$number.', style: faint),
            ),
          ),
          Expanded(
            child: white == null
                ? ExcludeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text('…', style: faint),
                    ),
                  )
                : _MoveButton.inRow(white, list: list),
          ),
          Expanded(child: black == null ? const SizedBox() : _MoveButton.inRow(black, list: list)),
        ],
      ),
    );
  }
}

class _Comment extends StatelessWidget {
  const _Comment(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
      child: Text(
        text,
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

class _Variation extends StatelessWidget {
  const _Variation(this.parts, {required this.list});

  final List<VariationPart> parts;
  final _MoveListState list;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 8, 4),
      padding: const EdgeInsets.only(left: 8),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: theme.colorScheme.outlineVariant, width: 2)),
      ),
      child: Text.rich(
        TextSpan(
          children: [
            for (final part in parts)
              switch (part) {
                VariationMove() => WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  // The text around it scales it as a whole.
                  child: MediaQuery.withNoTextScaling(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (part.opening.isNotEmpty) Text(part.opening),
                        _MoveButton.inText(part.node, hasNumber: part.hasNumber, list: list),
                        if (part.closing.isNotEmpty) Text(part.closing),
                        const SizedBox(width: 3),
                      ],
                    ),
                  ),
                ),
                VariationComment(:final opening, :final text, :final closing) => TextSpan(
                  text: '$opening$text$closing  ',
                ),
              },
          ],
        ),
        style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
      ),
    );
  }
}

/// A move that opens the game there.
class _MoveButton extends StatelessWidget {
  /// Has a fixed place in a table, with the number of the move beside it.
  _MoveButton.inRow(this.node, {required this.list})
    : isInText = false,
      hasNumber = false,
      super(key: _MoveKey(list, node));

  /// Is as wide as the move.
  _MoveButton.inText(this.node, {required this.hasNumber, required this.list})
    : isInText = true,
      super(key: _MoveKey(list, node));

  final MoveNode node;
  final bool isInText;
  final bool hasNumber;
  final _MoveListState list;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isCurrent = identical(list.widget.game.current, node);
    final text = hasNumber ? node.numberedFigurine : node.figurine;
    final style = (isInText ? theme.textTheme.bodyMedium : theme.textTheme.bodyLarge)?.copyWith(
      color: isCurrent ? colors.onTertiaryContainer : colors.onSurface,
      fontWeight: isInText ? null : FontWeight.w500,
    );
    final height = switch ((isInText, context.hasMouse)) {
      (false, false) => list.widget.isCompact ? 36.0 : 48.0,
      (true, false) => 40.0,
      (false, true) => 34.0,
      (true, true) => 26.0,
    };
    const radius = BorderRadius.all(Radius.circular(6));

    return Semantics(
      container: true,
      selected: isCurrent,
      // A link in a text may be smaller than a button.
      button: !isInText,
      link: isInText,
      child: Material(
        type: isCurrent ? MaterialType.canvas : MaterialType.transparency,
        color: isCurrent ? colors.tertiaryContainer : null,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          // The arrow keys lead to every move. The Tab key would have to pass all of them to get to
          // what is below the list.
          canRequestFocus: false,
          onTap: () => list.widget.onOpen(node),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: height),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: isInText ? 3 : 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                widthFactor: isInText ? 1 : null,
                heightFactor: 1,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text.rich(
                    TextSpan(
                      text: text,
                      children: [
                        TextSpan(
                          text: node.signs,
                          style: TextStyle(color: node.signColor(theme.colorScheme)),
                        ),
                      ],
                    ),
                    semanticsLabel: node.inFullWords(l10n),
                    softWrap: false,
                    style: style,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Finds the button for a move in one list. The same game can be in several.
class _MoveKey extends GlobalKey {
  const _MoveKey(this.list, this.node) : super.constructor();

  final _MoveListState list;
  final MoveNode node;

  @override
  bool operator ==(Object other) =>
      other is _MoveKey && identical(other.list, list) && identical(other.node, node);

  @override
  int get hashCode => Object.hash(identityHashCode(list), identityHashCode(node));
}

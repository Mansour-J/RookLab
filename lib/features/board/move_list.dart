import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/move_list_items.dart';
import 'package:rooklab/features/board/move_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';

final _itemsProvider = Provider<List<MoveListItem>>(
  (ref) => moveListItems(ref.watch(boardControllerProvider.select((state) => state.game.start))),
);

/// All moves of the game on the board, to read and to jump to.
class MoveList extends ConsumerStatefulWidget {
  const MoveList({super.key});

  @override
  ConsumerState<MoveList> createState() => _MoveListState();
}

class _MoveListState extends ConsumerState<MoveList> {
  final _scroll = ScrollController();
  final _listKey = GlobalKey();
  double? _height;

  @override
  void initState() {
    super.initState();
    _showCurrentMove();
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
        final node = ref.read(boardControllerProvider).game.current;
        final position = _scroll.position;
        if (node is! MoveNode) {
          _scrollTo(position.minScrollExtent);
        } else if (GlobalObjectKey(node).currentContext?.findRenderObject() case final button?) {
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

    final index = ref.read(_itemsProvider).indexWhere((item) => item.contains(node));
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

  @override
  Widget build(BuildContext context) {
    ref.listen(
      boardControllerProvider.select((state) => state.game.current),
      (_, _) => _showCurrentMove(),
    );
    final items = ref.watch(_itemsProvider);
    final tags = ref.watch(boardControllerProvider.select((state) => state.game.tags));
    final result = ref.watch(boardControllerProvider.select((state) => state.game.result));
    final title = _GameTitle.of(tags);
    if (items.isEmpty && title == null) return const _NoMoves();

    return NotificationListener<ScrollMetricsNotification>(
      onNotification: _onMetricsChanged,
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(child: title ?? const SizedBox(height: 4)),
          SliverList.builder(
            key: _listKey,
            itemCount: items.length,
            itemBuilder: (context, index) => switch (items[index]) {
              final MoveRow row => _Row(row),
              final CommentItem comment => _Comment(comment.text),
              final VariationItem variation => _Variation(variation.parts),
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

class _NoMoves extends StatelessWidget {
  const _NoMoves();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
        child: Text(
          AppLocalizations.of(context).noMovesYet,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}

/// Who played, and where and when.
class _GameTitle extends StatelessWidget {
  const _GameTitle({required this.players, required this.occasion});

  final String? players;
  final String? occasion;

  /// Null if the tags of the game tell nothing about it.
  static _GameTitle? of(Map<String, String> tags) {
    final players = [?tags['White'], ?tags['Black']];
    // Unknown parts of a date are written as question marks.
    final date = tags['Date']?.split('.').takeWhile((part) => !part.contains('?')).join('-');
    final occasion = [?tags['Event'], if (date != null && date.isNotEmpty) date];
    if (players.isEmpty && occasion.isEmpty) return null;
    return _GameTitle(
      players: players.isEmpty ? null : players.join(' – '),
      occasion: occasion.isEmpty ? null : occasion.join(', '),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: MergeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (players case final players?) Text(players, style: theme.textTheme.titleSmall),
            if (occasion case final occasion?)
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
  const _Row(this.row);

  final MoveRow row;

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
                : _MoveButton.inRow(white),
          ),
          Expanded(child: black == null ? const SizedBox() : _MoveButton.inRow(black)),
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
  const _Variation(this.parts);

  final List<VariationPart> parts;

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
                        _MoveButton.inText(part.node, hasNumber: part.hasNumber),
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
class _MoveButton extends ConsumerWidget {
  /// Has a fixed place in a table, with the number of the move beside it.
  _MoveButton.inRow(this.node) : isInText = false, hasNumber = false, super(key: _keyOf(node));

  /// Is as wide as the move.
  _MoveButton.inText(this.node, {required this.hasNumber})
    : isInText = true,
      super(key: _keyOf(node));

  final MoveNode node;
  final bool isInText;
  final bool hasNumber;

  static Key _keyOf(MoveNode node) => GlobalObjectKey(node);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isCurrent = ref.watch(
      boardControllerProvider.select((state) => identical(state.game.current, node)),
    );

    final text = '${hasNumber ? node.numbered : node.san}${node.signs}';
    final style = isInText ? theme.textTheme.bodyMedium : theme.textTheme.bodyLarge;
    final height = switch ((isInText, context.hasMouse)) {
      (false, false) => 48.0,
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
          onTap: () => ref.read(boardControllerProvider.notifier).goTo(node),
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
                  child: Text(
                    text,
                    semanticsLabel: node.inFullWords(l10n),
                    softWrap: false,
                    style: style?.copyWith(
                      color: isCurrent ? colors.onTertiaryContainer : colors.onSurface,
                      fontWeight: isInText ? null : FontWeight.w500,
                    ),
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

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/features/books/book_text.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';

/// The text of a game in a book, where every move leads to its position.
class BookView extends StatefulWidget {
  const BookView({
    super.key,
    required this.game,
    required this.isSoFar,
    required this.onOpen,
    required this.scale,
    required this.header,
    required this.footer,
  });

  final Game game;

  /// Whether to show only what leads to the current position, for somebody who looks for the next move.
  final bool isSoFar;

  final ValueChanged<MoveNode> onOpen;

  /// How large the text is.
  final double scale;

  final Widget header;
  final Widget footer;

  @override
  State<BookView> createState() => _BookViewState();
}

class _BookViewState extends State<BookView> {
  late List<BookParagraph> _paragraphs = _read();
  final _scroll = ScrollController();
  final _keys = <int, GlobalKey>{};
  static const _center = ValueKey('center');

  /// The item from which the list is laid out, in both directions. A game can have thousands of
  /// paragraphs, and nobody knows how high they are. So to go far, the list starts again from there.
  int _anchor = 0;

  /// Where in the view the current move goes if it was out of sight.
  static const _readingLine = 0.2;

  /// The header, the paragraphs and the footer.
  int get _length => _paragraphs.length + 2;

  List<BookParagraph> _read() =>
      widget.isSoFar ? bookParagraphsSoFar(widget.game) : bookParagraphs(widget.game.start);

  @override
  void initState() {
    super.initState();
    _showCurrentMove();
  }

  @override
  void didUpdateWidget(BookView old) {
    super.didUpdateWidget(old);
    final isMoved = !identical(old.game.current, widget.game.current);
    if (!identical(old.game.start, widget.game.start) ||
        old.isSoFar != widget.isSoFar ||
        (widget.isSoFar && isMoved)) {
      _paragraphs = _read();
      if (_anchor >= _length) _anchor = _length - 1;
    }
    if (isMoved || old.isSoFar != widget.isSoFar) _showCurrentMove();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _showCurrentMove({bool canJump = true}) => WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      final node = widget.game.current;
      final index = _paragraphs.indexWhere((paragraph) => paragraph.contains(node));
      final position = _scroll.position;
      final item = index + 1;
      if (_keys[index]?.currentContext?.findRenderObject() case final RenderParagraph text?
          when index >= 0) {
        final box = text.getBoxesForSelection(_paragraphs[index].selectionOf(node)).firstOrNull;
        final reveal = RenderAbstractViewport.of(text)
            .getOffsetToReveal(text, 0, rect: box?.toRect());
        final top = reveal.offset - position.pixels;
        final height = position.viewportDimension;
        // The next words should be in sight too.
        if (top >= 0 && top + reveal.rect.height <= height * 0.75) return;
        _scrollTo(reveal.offset - height * _readingLine);
      } else if (item == 0 && _anchor == 0) {
        _scrollTo(position.minScrollExtent);
      } else if (canJump) {
        setState(() => _anchor = item);
        position.jumpTo(0);
        _showCurrentMove(canJump: false);
      }
    })
    ..ensureVisualUpdate();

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

  Widget _itemAt(int index) {
    if (index == 0) return widget.header;
    if (index == _length - 1) return widget.footer;
    return _Paragraph(
      _paragraphs[index - 1],
      textKey: _keys[index - 1] ??= GlobalKey(),
      current: widget.game.current,
      scale: widget.scale,
      onOpen: widget.onOpen,
    );
  }

  @override
  Widget build(BuildContext context) => CustomScrollView(
    controller: _scroll,
    center: _center,
    slivers: [
      SliverList.builder(
        itemCount: _anchor,
        itemBuilder: (context, index) => _itemAt(_anchor - 1 - index),
      ),
      SliverList.builder(
        key: _center,
        itemCount: _length - _anchor,
        itemBuilder: (context, index) => _itemAt(_anchor + index),
      ),
    ],
  );
}

extension on BookPart {
  /// With a space that belongs to the part before it, so that lines do not start with one.
  String get written => switch (this) {
    BookWords(:final text) => '$text ',
    BookMove(:final node, :final hasNumber) =>
      '${hasNumber ? node.numberedFigurine : node.figurine}${node.signs} ',
  };
}

extension on BookParagraph {
  /// Where the move is in the text.
  TextSelection selectionOf(GameNode node) {
    var offset = 0;
    for (final part in parts) {
      final length = part.written.length;
      if (part is BookMove && identical(part.node, node)) {
        return TextSelection(baseOffset: offset, extentOffset: offset + length - 1);
      }
      offset += length;
    }
    return const TextSelection.collapsed(offset: 0);
  }
}

class _Paragraph extends StatefulWidget {
  const _Paragraph(
    this.paragraph, {
    required this.textKey,
    required this.current,
    required this.scale,
    required this.onOpen,
  });

  final BookParagraph paragraph;
  final Key textKey;
  final GameNode current;
  final double scale;
  final ValueChanged<MoveNode> onOpen;

  @override
  State<_Paragraph> createState() => _ParagraphState();
}

class _ParagraphState extends State<_Paragraph> {
  final _recognizers = <MoveNode, TapGestureRecognizer>{};

  /// Deeper variations are not moved further to the right.
  static const _maxIndents = 4;

  TapGestureRecognizer _recognizerFor(MoveNode node) =>
      (_recognizers[node] ??= TapGestureRecognizer())..onTap = () => widget.onOpen(node);

  @override
  void dispose() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final BookParagraph(:parts, :depth) = widget.paragraph;
    final base = theme.textTheme.bodyLarge!;
    final size = base.fontSize! * widget.scale * (depth == 0 ? 1 : 0.94);
    final isMainLine = depth == 0;

    final text = Text.rich(
      key: widget.textKey,
      TextSpan(
        children: [
          for (final part in parts)
            switch (part) {
              BookWords() => TextSpan(text: part.written),
              BookMove(:final node) => TextSpan(
                recognizer: _recognizerFor(node),
                semanticsLabel: '${node.inFullWords(l10n)} ',
                mouseCursor: SystemMouseCursors.click,
                style: identical(node, widget.current)
                    ? TextStyle(
                        color: colors.onTertiaryContainer,
                        backgroundColor: colors.tertiaryContainer,
                        fontWeight: isMainLine ? FontWeight.w700 : FontWeight.w600,
                      )
                    : TextStyle(
                        color: isMainLine ? colors.onSurface : colors.primary,
                        fontWeight: isMainLine ? FontWeight.w700 : null,
                      ),
                text: part.written,
              ),
            },
        ],
      ),
      style: base.copyWith(
        fontSize: size,
        height: 1.55,
        color: isMainLine ? colors.onSurface : colors.onSurfaceVariant,
      ),
    );
    if (isMainLine) {
      return Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 4), child: text);
    }
    final indent = 12.0 * (depth > _maxIndents ? _maxIndents : depth);
    return Padding(
      padding: EdgeInsets.fromLTRB(4 + indent, 3, 16, 3),
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: colors.outlineVariant, width: 2)),
        ),
        child: Padding(padding: const EdgeInsets.only(left: 10), child: text),
      ),
    );
  }
}

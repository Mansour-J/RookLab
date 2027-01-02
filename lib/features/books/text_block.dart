import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/documents/picture_size.dart';
import 'package:rooklab/documents/text_document.dart';

/// A paragraph, a picture or a table of a book whose text flows.
class TextBlock extends StatelessWidget {
  const TextBlock(
    this.block, {
    super.key,
    required this.document,
    required this.scale,
    required this.onOpen,
    required this.buildDiagrams,
  });

  final Block block;
  final TextDocument document;

  /// How large the text is.
  final double scale;

  /// Goes to a page.
  final ValueChanged<int> onOpen;

  /// What is in front of a picture of this size.
  final List<Widget> Function(Size size) buildDiagrams;

  /// How large a diagram in letters is, and how much larger a picture is than in its file at most. Many were made for
  /// screens that were not as sharp as those of today.
  static const _boardSize = 300.0;
  static const _enlarged = 1.25;

  @override
  Widget build(BuildContext context) {
    final block = this.block;
    return switch (block) {
      Paragraph() => _ParagraphView(block, document: document, scale: scale, onOpen: onOpen),
      PictureBlock() => _PictureView(
        block,
        document: document,
        scale: scale * _enlarged,
        buildDiagrams: buildDiagrams,
      ),
      BoardBlock(:final fen) => LayoutBuilder(
        builder: (context, constraints) {
          final size = math.min(_boardSize * scale, constraints.maxWidth);
          return Center(
            child: SizedBox.square(
              dimension: size,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  MiniBoard(fen: fen, size: size),
                  ...buildDiagrams(Size.square(size)),
                ],
              ),
            ),
          );
        },
      ),
      TableBlock(:final rows) => _TableView(rows, document: document, scale: scale, onOpen: onOpen),
      RuleBlock() => const Divider(height: 24),
    };
  }
}

class _ParagraphView extends StatelessWidget {
  const _ParagraphView(
    this.paragraph, {
    required this.document,
    required this.scale,
    required this.onOpen,
  });

  final Paragraph paragraph;
  final TextDocument document;
  final double scale;
  final ValueChanged<int> onOpen;

  /// How much larger headings are than the text, the most important ones first.
  static const _headings = [1.7, 1.45, 1.25, 1.1];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final Paragraph(:heading, :indent, :marker, :isCentred, :hasFixedWidth) = paragraph;
    final base = theme.textTheme.bodyLarge!;
    final factor = heading == 0 ? 1.0 : _headings[math.min(heading, _headings.length) - 1];
    final style = base.copyWith(
      fontSize: base.fontSize! * scale * factor,
      height: heading == 0 ? 1.55 : 1.3,
      fontWeight: heading == 0 ? null : FontWeight.w700,
      fontFamily: hasFixedWidth ? 'monospace' : null,
    );
    final text = _WordsView(
      paragraph.words,
      document: document,
      style: style,
      align: isCentred ? TextAlign.center : TextAlign.start,
      onOpen: onOpen,
    );
    return Semantics(
      header: heading > 0,
      child: Padding(
        padding: EdgeInsets.only(left: indent * 20.0, top: heading == 0 ? 0 : 12),
        child: marker == null
            ? SizedBox(width: double.infinity, child: text)
            : Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(marker, style: style),
                  ),
                  Expanded(child: text),
                ],
              ),
      ),
    );
  }
}

/// Words with everything that can be between them: emphasis, links and the pictures of pieces.
class _WordsView extends StatefulWidget {
  const _WordsView(
    this.words, {
    required this.document,
    required this.style,
    this.align = TextAlign.start,
    required this.onOpen,
  });

  final List<Words> words;
  final TextDocument document;
  final TextStyle style;
  final TextAlign align;
  final ValueChanged<int> onOpen;

  @override
  State<_WordsView> createState() => _WordsViewState();
}

class _WordsViewState extends State<_WordsView> {
  final _recognizers = <int, TapGestureRecognizer>{};
  final _pictures = <String, Uint8List?>{};

  @override
  void dispose() {
    for (final recognizer in _recognizers.values) {
      recognizer.dispose();
    }
    super.dispose();
  }

  TapGestureRecognizer _recognizerFor(int page) =>
      (_recognizers[page] ??= TapGestureRecognizer())..onTap = () => widget.onOpen(page);

  InlineSpan _spanOf(Words words) {
    final (:text, :isBold, :isItalic, :isRaised, :link, :picture) = words;
    final size = widget.style.fontSize!;
    if (picture != null) {
      final file = _pictures[picture] ??= widget.document.pictureFile(picture);
      if (file == null) return TextSpan(text: text);
      return WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: ColoredBox(
          color: Colors.white,
          child: Image.memory(
            file,
            height: size * 1.2,
            semanticLabel: text,
            errorBuilder: (_, _, _) => Text(text),
          ),
        ),
      );
    }
    final page = link == null ? null : widget.document.pageOfLink(link);
    final color = page == null ? null : Theme.of(context).colorScheme.primary;
    final style = TextStyle(
      fontWeight: isBold ? FontWeight.w700 : null,
      fontStyle: isItalic ? FontStyle.italic : null,
      color: color,
    );
    if (!isRaised) {
      return TextSpan(
        text: text,
        style: style,
        recognizer: page == null ? null : _recognizerFor(page),
        mouseCursor: page == null ? null : SystemMouseCursors.click,
      );
    }
    final note = Transform.translate(
      offset: Offset(0, -size * 0.35),
      child: Text(
        text,
        style: widget.style.merge(style).copyWith(fontSize: size * 0.72, height: 1),
      ),
    );
    return WidgetSpan(
      child: page == null ? note : InkWell(onTap: () => widget.onOpen(page), child: note),
    );
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(children: [for (final words in widget.words) _spanOf(words)]),
    style: widget.style,
    textAlign: widget.align,
  );
}

class _PictureView extends StatefulWidget {
  const _PictureView(
    this.block, {
    required this.document,
    required this.scale,
    required this.buildDiagrams,
  });

  final PictureBlock block;
  final TextDocument document;
  final double scale;
  final List<Widget> Function(Size size) buildDiagrams;

  @override
  State<_PictureView> createState() => _PictureViewState();
}

class _PictureViewState extends State<_PictureView> {
  late final Uint8List? _file = widget.document.pictureFile(widget.block.name);
  late final Size? _size = _file == null ? null : sizeOfPicture(_file);

  @override
  Widget build(BuildContext context) {
    final description = widget.block.description;
    final missing = description == null ? const SizedBox() : Center(child: Text(description));
    final (file, size) = (_file, _size);
    if (file == null || size == null) return missing;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(size.width * widget.scale, constraints.maxWidth);
        // Known before the picture is there, so that the text does not move when it comes.
        final shown = Size(width, width * size.height / size.width);
        return Center(
          child: SizedBox.fromSize(
            size: shown,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: ColoredBox(
                    // Black lines on nothing would not be seen on a dark page.
                    color: Colors.white,
                    child: Image.memory(
                      file,
                      fit: BoxFit.fill,
                      cacheWidth: math.min(
                        size.width.round(),
                        math.max(1, (width * MediaQuery.devicePixelRatioOf(context)).ceil()),
                      ),
                      semanticLabel: description,
                      excludeFromSemantics: description == null,
                      errorBuilder: (_, _, _) => missing,
                    ),
                  ),
                ),
                ...widget.buildDiagrams(shown),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _TableView extends StatelessWidget {
  const _TableView(this.rows, {required this.document, required this.scale, required this.onOpen});

  final List<List<List<Words>>> rows;
  final TextDocument document;
  final double scale;
  final ValueChanged<int> onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyMedium!;
    final columns = rows.map((row) => row.length).reduce(math.max);
    return Table(
      defaultColumnWidth: const IntrinsicColumnWidth(),
      border: TableBorder(horizontalInside: BorderSide(color: theme.colorScheme.outlineVariant)),
      children: [
        for (final row in rows)
          TableRow(
            children: [
              for (var column = 0; column < columns; column++)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  child: _WordsView(
                    row.elementAtOrNull(column) ?? const [],
                    document: document,
                    style: base.copyWith(fontSize: base.fontSize! * scale, height: 1.4),
                    onOpen: onOpen,
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

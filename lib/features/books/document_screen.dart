import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/diagrams.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/documents/text_document.dart';
import 'package:rooklab/features/books/book_settings.dart';
import 'package:rooklab/features/books/diagram_frame.dart';
import 'package:rooklab/features/books/diagram_panel.dart';
import 'package:rooklab/features/books/diagrams_screen.dart';
import 'package:rooklab/features/books/document_dialogs.dart';
import 'package:rooklab/features/books/document_tile.dart';
import 'package:rooklab/features/books/pages_controller.dart';
import 'package:rooklab/features/books/printed_page.dart';
import 'package:rooklab/features/books/printed_pages.dart';
import 'package:rooklab/features/books/split_view.dart';
import 'package:rooklab/features/books/text_pages.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/storage/document_table.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/report_storage_error.dart';

/// A book with pages, and a board for the diagrams in it.
class DocumentScreen extends ConsumerWidget {
  const DocumentScreen(this.id, {super.key, this.page, this.diagram, required this.board});

  final String id;

  /// Where to open it. Otherwise it is where the user was.
  final int? page;

  /// The number of a diagram on that [page], to open it too.
  final int? diagram;

  final BoardBeside board;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final row = ref.watch(documentRowProvider(id));
    if (row == null) return _Nothing(title: l10n.destinationBooks, text: l10n.bookGone);
    return switch (ref.watch(openDocumentProvider(id))) {
      AsyncData(:final value) => _Reader(
        row,
        value,
        key: ValueKey(id),
        page: page,
        diagram: diagram,
        board: board,
      ),
      AsyncError(:final error) => _Nothing(
        title: row.title,
        text: switch (error) {
          DocumentException(problem: DocumentProblem.missing) => l10n.documentMissingHelp,
          DocumentException(:final problem) => problem.inWords(l10n),
          _ => l10n.documentDamaged,
        },
        button: _ChooseAgain(id),
      ),
      _ => _Nothing(title: row.title),
    };
  }
}

/// In place of the pages, while the file is opened and if it cannot be.
class _Nothing extends StatelessWidget {
  const _Nothing({required this.title, this.text, this.button});

  final String title;
  final String? text;
  final Widget? button;

  @override
  Widget build(BuildContext context) {
    final text = this.text;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.pop(),
          tooltip: AppLocalizations.of(context).backToBooks,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(title),
      ),
      body: Center(
        child: text == null
            ? const CircularProgressIndicator()
            : SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(
                    spacing: 20,
                    children: [
                      Text(text, textAlign: TextAlign.center),
                      ?button,
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}

/// Lets the user choose the file of a book again.
class _ChooseAgain extends ConsumerStatefulWidget {
  const _ChooseAgain(this.id);

  final String id;

  @override
  ConsumerState<_ChooseAgain> createState() => _ChooseAgainState();
}

class _ChooseAgainState extends ConsumerState<_ChooseAgain> {
  bool _isAdding = false;

  Future<void> _choose() async {
    final l10n = AppLocalizations.of(context);
    String? message;
    String? other;
    try {
      final file = (await ref.read(chooseBooksProvider)()).firstOrNull;
      if (file == null || !mounted) return;
      setState(() => _isAdding = true);
      final added = await ref.read(documentsProvider.notifier).add(file);
      if (added == null) {
        message = l10n.notABook;
      } else if (added.id != widget.id) {
        message = l10n.documentOtherFile;
        other = added.id;
      }
    } on DocumentException catch (error) {
      message = error.problem.inWords(l10n);
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while adding a book');
      message = l10n.bookNotAdded;
    }
    if (!mounted) return;
    setState(() => _isAdding = false);
    if (message != null) showMessage(context, message);
    if (other != null) context.go(documentLocation(other));
  }

  @override
  Widget build(BuildContext context) => _isAdding
      ? const CircularProgressIndicator()
      : FilledButton.icon(
          onPressed: _choose,
          icon: const Icon(Icons.folder_open),
          label: Text(AppLocalizations.of(context).documentChooseFile),
        );
}

class _Reader extends ConsumerStatefulWidget {
  const _Reader(
    this.row,
    this.document, {
    super.key,
    required this.page,
    required this.diagram,
    required this.board,
  });

  final DocumentRow row;
  final Document document;
  final int? page;
  final int? diagram;
  final BoardBeside board;

  @override
  ConsumerState<_Reader> createState() => _ReaderState();
}

class _ReaderState extends ConsumerState<_Reader> {
  late final _pages = PagesController(
    widget.page?.toDouble() ?? pageOf(widget.row.place, length: widget.document.length),
  );

  /// The diagram on the board.
  DiagramPlace? _open;

  /// How much of a window the keys move the pages.
  static const _step = 0.16;
  static const _window = 0.9;
  static const _zoomStep = 1.2;

  String get _id => widget.row.id;

  /// Flowing text is as light or dark as the rest of the app.
  bool get _isPrinted => widget.document is PrintedDocument;

  @override
  void initState() {
    super.initState();
    _openFromLink();
    _pages.addListener(_onMoved);
    _lookInSight();
  }

  @override
  void didUpdateWidget(_Reader old) {
    super.didUpdateWidget(old);
    if (widget.page == old.page && widget.diagram == old.diagram) return;
    _openFromLink();
    if (widget.page case final page?) _pages.goTo(page.toDouble());
  }

  void _openFromLink() {
    if (widget.diagram case final number?) {
      _open = (document: _id, page: widget.page ?? 1, number: number);
    }
  }

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _onMoved() {
    ref.read(documentsProvider.notifier).setPlace(_id, placeOf(_pages.place));
    _lookInSight();
  }

  void _lookInSight() => ref
      .read(diagramFinderProvider(_id).notifier)
      .onInSight(first: _pages.inSight.first, last: _pages.inSight.last);

  void _openDiagram(Diagram diagram) {
    setState(() => _open = diagram.place);
    // The board beside it may leave less room for the page.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _pages.show(diagram);
    });
  }

  void _close() => setState(() => _open = null);

  Future<void> _askForPage() async {
    final page = await askForPage(context, current: _pages.page, total: widget.document.length);
    if (page != null) _pages.goTo(page.toDouble());
  }

  Future<void> _chooseChapter() async {
    final page = await chooseChapter(context, widget.document.chapters, current: _pages.page);
    if (page != null) _pages.goTo(page.toDouble());
  }

  void _resizeText({required bool isLarger}) {
    final index = ref.read(bookTextSizeProvider).index + (isLarger ? 1 : -1);
    final size = BookTextSize.values.elementAtOrNull(math.max(0, index));
    if (size != null) unawaited(ref.read(bookTextSizeProvider.notifier).select(size));
  }

  void _toggleDark() {
    final isDark = ref.read(darkPagesProvider);
    unawaited(ref.read(darkPagesProvider.notifier).select(!isDark));
  }

  void _toggleLooking() {
    final isLooking = ref.read(findsDiagramsProvider);
    unawaited(ref.read(findsDiagramsProvider.notifier).select(!isLooking));
  }

  List<PageKey> _keys(AppLocalizations l10n) => [
    PageKey(const [Keys.down], l10n.documentDown, () => _pages.scrollBy(_step)),
    PageKey(const [Keys.up], l10n.documentUp, () => _pages.scrollBy(-_step)),
    PageKey(
      const [Keys.nextGame, SingleActivator(LogicalKeyboardKey.space)],
      l10n.documentNextWindow,
      () => _pages.scrollBy(_window),
    ),
    PageKey(
      const [Keys.previousGame, SingleActivator(LogicalKeyboardKey.space, shift: true)],
      l10n.documentPreviousWindow,
      () => _pages.scrollBy(-_window),
    ),
    PageKey(const [Keys.forward], l10n.documentNextPage, () => _pages.goTo(_pages.page + 1)),
    PageKey(const [Keys.back], l10n.documentPreviousPage, () {
      // First to the start of this one.
      final place = _pages.place;
      _pages.goTo(place % 1 > 0.05 ? place.floorToDouble() : math.max(1, place.floor() - 1));
    }),
    PageKey(const [Keys.toStart], l10n.documentFirstPage, () => _pages.goTo(1)),
    PageKey(
      const [Keys.toEnd],
      l10n.documentLastPage,
      () => _pages.goTo(widget.document.length.toDouble()),
    ),
    PageKey(
      const [SingleActivator(LogicalKeyboardKey.keyG, includeRepeats: false)],
      l10n.documentGoToPage,
      _askForPage,
    ),
    if (widget.document.chapters.isNotEmpty)
      PageKey(
        const [SingleActivator(LogicalKeyboardKey.keyC, includeRepeats: false)],
        l10n.documentContents,
        _chooseChapter,
      ),
    PageKey(
      const [
        SingleActivator(LogicalKeyboardKey.add),
        SingleActivator(LogicalKeyboardKey.numpadAdd),
        SingleActivator(LogicalKeyboardKey.equal),
        SingleActivator(LogicalKeyboardKey.equal, shift: true),
        SingleActivator(LogicalKeyboardKey.add, control: true),
        SingleActivator(LogicalKeyboardKey.equal, control: true),
      ],
      l10n.documentZoomIn,
      () => _pages.zoomBy(_zoomStep),
    ),
    PageKey(
      const [
        SingleActivator(LogicalKeyboardKey.minus),
        SingleActivator(LogicalKeyboardKey.numpadSubtract),
        SingleActivator(LogicalKeyboardKey.minus, control: true),
      ],
      l10n.documentZoomOut,
      () => _pages.zoomBy(1 / _zoomStep),
    ),
    if (_isPrinted)
      PageKey(
        const [SingleActivator(LogicalKeyboardKey.keyD, includeRepeats: false)],
        l10n.documentDarkPages,
        _toggleDark,
      ),
    if (_open != null)
      PageKey(
        const [SingleActivator(LogicalKeyboardKey.escape, includeRepeats: false)],
        l10n.documentCloseBoard,
        _close,
        worksWhileTyping: true,
      ),
  ];

  Widget _buildPages(Map<int, List<Diagram>> diagrams, {required bool isDark}) {
    List<Widget> frames(int page, int picture, Size size) => [
      for (final diagram in diagrams[page] ?? const <Diagram>[])
        if (diagram.picture == picture)
          Positioned.fromRect(
            rect: Rect.fromLTRB(
              diagram.area.left * size.width,
              diagram.area.top * size.height,
              diagram.area.right * size.width,
              diagram.area.bottom * size.height,
            ).inflate(3),
            child: DiagramFrame(
              diagram,
              isOpen: diagram.place == _open,
              onTap: () => _openDiagram(diagram),
            ),
          ),
    ];
    return switch (widget.document) {
      final PrintedDocument document => PrintedPages(
        document: document,
        controller: _pages,
        zoom: ref.read(documentZoomProvider),
        onZoomChosen: (zoom) => unawaited(ref.read(documentZoomProvider.notifier).select(zoom)),
        buildPage: (page, partInSight) => PrintedPage(
          document: document,
          page: page,
          sight: _pages,
          partInSight: partInSight,
          isDark: isDark,
          diagrams: [for (final diagram in diagrams[page] ?? const <Diagram>[]) diagram.area],
        ),
        buildDiagrams: (page, size) => frames(page, 0, size),
      ),
      final TextDocument document => TextPages(
        document: document,
        controller: _pages,
        scale: ref.watch(bookTextSizeProvider).scale,
        onResized: _resizeText,
        buildDiagrams: frames,
      ),
      final document => throw UnsupportedError('Nothing shows a ${document.runtimeType}'),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isDark = _isPrinted && ref.watch(darkPagesProvider);
    final diagrams = ref.watch(diagramsOnPagesProvider(_id));
    final open = _open == null
        ? null
        : diagrams[_open!.page]?.where((it) => it.place == _open).firstOrNull;

    return PopScope(
      canPop: open == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _close();
      },
      child: PageShortcuts(
        keys: _keys(l10n),
        child: Builder(
          builder: (context) => Scaffold(
            backgroundColor: isDark ? const Color(0xFF121212) : null,
            body: SafeArea(
              child: SplitView(
                size: ref.watch(documentBoardSizeProvider),
                onResized: (size) =>
                    unawaited(ref.read(documentBoardSizeProvider.notifier).select(size)),
                label: l10n.documentBoardSize,
                first: Column(
                  children: [
                    _Bar(
                      widget.row,
                      widget.document,
                      pages: _pages,
                      onGoToPage: _askForPage,
                      onContents: _chooseChapter,
                      onDark: _toggleDark,
                      onLooking: _toggleLooking,
                      onDiagrams: () => unawaited(context.push(diagramsLocation(book: _id))),
                    ),
                    Expanded(
                      // Whoever touches the page wants the keys to work there, and not on the board beside it.
                      child: Listener(
                        onPointerDown: (_) => Focus.of(context).requestFocus(),
                        child: _buildPages(diagrams, isDark: isDark),
                      ),
                    ),
                  ],
                ),
                second: open == null
                    ? null
                    : DiagramPanel(
                        open,
                        title: widget.row.title,
                        document: widget.document,
                        board: widget.board,
                        onOpen: _openDiagram,
                        onShowPage: () {
                          _pages.show(open);
                          if (SplitView.isInFront(context)) _close();
                        },
                        onClose: _close,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Above the pages: where one is, and what else one can do.
class _Bar extends ConsumerWidget {
  const _Bar(
    this.row,
    this.document, {
    required this.pages,
    required this.onGoToPage,
    required this.onContents,
    required this.onDark,
    required this.onLooking,
    required this.onDiagrams,
  });

  final DocumentRow row;
  final Document document;
  final PagesController pages;
  final VoidCallback onGoToPage;
  final VoidCallback onContents;
  final VoidCallback onDark;
  final VoidCallback onLooking;
  final VoidCallback onDiagrams;

  /// What a sign needs, and what the title should have at least.
  static const _button = 48.0;
  static const _title = 180.0;

  /// What [label] needs as a button with its name on it.
  static double _widthOf(BuildContext context, String label) {
    final painter = TextPainter(
      text: TextSpan(text: label, style: Theme.of(context).textTheme.labelLarge),
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    )..layout();
    final width = painter.width;
    painter.dispose();
    // The icon, and the space around both.
    return width + 24 + 12 + 24;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isDark = ref.watch(darkPagesProvider);
    final isLooking = ref.watch(findsDiagramsProvider);
    final (:done, :total) = ref.watch(diagramFinderProvider(row.id));
    final isBusy = isLooking && done < total;
    final actions = [
      if (document.chapters.isNotEmpty) (Icons.toc, l10n.documentContents, onContents, null),
      (Icons.zoom_in, l10n.documentZoomIn, () => pages.zoomBy(_ReaderState._zoomStep), null),
      (Icons.zoom_out, l10n.documentZoomOut, () => pages.zoomBy(1 / _ReaderState._zoomStep), null),
      if (document is PrintedDocument)
        (
          isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
          l10n.documentDarkPages,
          onDark,
          isDark,
        ),
    ];
    return Column(
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            // What has no room for its name is in the menu, where it has one.
            var room = constraints.maxWidth - _title - 2 * _button - 12;
            final shown = actions.takeWhile((action) {
              room -= _widthOf(context, action.$2);
              return room >= 0;
            }).toList();
            return Padding(
              padding: const EdgeInsets.all(4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => context.pop(),
                    tooltip: l10n.backToBooks,
                    icon: const Icon(Icons.arrow_back),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    // The title belongs to it, because two lines of their own would be too low to tap.
                    child: Tooltip(
                      message: l10n.documentGoToPage,
                      child: AsButton(
                        child: InkWell(
                          onTap: onGoToPage,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: _button),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  row.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.titleSmall,
                                ),
                                ListenableBuilder(
                                  listenable: pages,
                                  builder: (context, _) => Text(
                                    l10n.documentProgress(pages.page, document.length),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: theme.colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  for (final (icon, label, action, isOn) in shown)
                    MergeSemantics(
                      child: Semantics(
                        toggled: isOn,
                        child: TextButton.icon(
                          onPressed: action,
                          icon: Icon(icon, size: 24),
                          label: Text(label),
                        ),
                      ),
                    ),
                  MenuAnchor(
                    menuChildren: [
                      for (final (icon, label, action, isOn) in [
                        ...actions.skip(shown.length),
                        (Icons.find_in_page_outlined, l10n.documentGoToPage, onGoToPage, null),
                        (Icons.apps, l10n.documentDiagrams, onDiagrams, null),
                        (
                          isLooking ? Icons.pause : Icons.image_search,
                          isLooking ? l10n.documentStopLooking : l10n.documentLook,
                          onLooking,
                          null,
                        ),
                      ])
                        AsButton(
                          isSelected: isOn,
                          child: MenuItemButton(
                            onPressed: action,
                            leadingIcon: Icon(icon),
                            trailingIcon: isOn ?? false ? const Icon(Icons.check) : null,
                            child: Text(label),
                          ),
                        ),
                    ],
                    builder: (context, menu, _) => IconButton(
                      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
                      tooltip: l10n.moreActions,
                      icon: const Icon(Icons.more_vert),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        // Always as high, so that the page does not move when it is done.
        SizedBox(
          height: 2,
          child: isBusy
              ? Tooltip(
                  message: l10n.documentLooking(done, total),
                  child: LinearProgressIndicator(
                    value: done / total,
                    minHeight: 2,
                    semanticsLabel: l10n.documentLooking(done, total),
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/features/books/diagram_filter.dart';
import 'package:rooklab/features/books/diagram_filter_sheet.dart';
import 'package:rooklab/features/books/diagram_panel.dart';
import 'package:rooklab/features/books/document_tile.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/position_words.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/storage/document_table.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/studies/keep_studies.dart';

/// Where one can search the diagrams of all books, or only of that with the identifier [book].
String diagramsLocation({String? book}) =>
    Uri(path: '/books/diagrams', queryParameters: book == null ? null : {'book': book}).toString();

/// The diagrams of all books, to search them, and to keep those that the user chooses.
class DiagramsScreen extends ConsumerStatefulWidget {
  const DiagramsScreen({super.key, this.book});

  /// The identifier of the book that is chosen at first.
  final String? book;

  @override
  ConsumerState<DiagramsScreen> createState() => _DiagramsScreenState();
}

class _DiagramsScreenState extends ConsumerState<DiagramsScreen> {
  late final _filter = ValueNotifier(DiagramFilter(document: widget.book));
  final _search = TextEditingController();

  /// What the user has chosen, to keep it. Null while they do not choose.
  Set<DiagramPlace>? _selected;

  static const _minTile = 168.0;

  @override
  void dispose() {
    _filter.dispose();
    _search.dispose();
    super.dispose();
  }

  void _toggle(DiagramPlace place) => setState(() {
    final selected = {...?_selected};
    if (!selected.remove(place)) selected.add(place);
    _selected = selected;
  });

  Future<void> _open(DiagramPlace place) async {
    await context.push(documentLocation(place.document, page: place.page, diagram: place.number));
    // The user may have corrected it, or written a note.
    if (mounted) ref.invalidate(soughtDiagramsProvider);
  }

  /// The chosen diagrams as games: with the note, and with what the user has played from them since the app was started.
  List<NewStudy> _games(List<SoughtDiagram> diagrams) {
    final l10n = AppLocalizations.of(context);
    final played = ref.read(diagramGamesProvider);
    final games = <NewStudy>[];
    for (final SoughtDiagram(:diagram, :book) in diagrams) {
      final game = played[diagram.place] ?? gameOfDiagram(diagram, title: book.title, l10n: l10n);
      if (game == null) continue;
      final note = diagram.note;
      final start = note == null
          ? game.start
          : game.start.withComments([note, ...game.start.comments]);
      games.add((
        name: l10n.documentDiagramPage(book.title, diagram.place.page),
        game: Game.from(start, tags: game.tags),
        side: diagram.bottom,
      ));
    }
    return games;
  }

  /// Says how many of the [chosen] diagrams are not among the [games], because nobody can play from them.
  void _tell(List<SoughtDiagram> chosen, List<NewStudy> games, {String? message}) {
    final left = chosen.length - games.length;
    final text = [
      ?message,
      if (left > 0) AppLocalizations.of(context).documentNotPossible(left),
    ].join('. ');
    if (text.isNotEmpty) showMessage(context, text);
  }

  Future<void> _keep(List<SoughtDiagram> chosen) async {
    final l10n = AppLocalizations.of(context);
    final games = _games(chosen);
    if (games.isEmpty) return _tell(chosen, games);
    if (!await ref.read(keepStudiesProvider)(games) || !mounted) return;
    setState(() => _selected = null);
    _tell(chosen, games, message: l10n.studyKept(games.length));
  }

  Future<void> _save(List<SoughtDiagram> chosen) async {
    final l10n = AppLocalizations.of(context);
    final games = _games(chosen);
    _tell(chosen, games);
    if (games.isEmpty) return;
    final text = [for (final (name: _, :game, side: _) in games) writePgn(game)].join('\n\n');
    try {
      final name = l10n.documentDiagramSearch;
      await ref.read(saveFileProvider)('$name.pgn', utf8.encode(text));
    } on Exception {
      if (mounted) showMessage(context, l10n.saveFailed);
    }
  }

  void _print(List<SoughtDiagram> chosen) {
    final games = _games(chosen);
    _tell(chosen, games);
    if (games.isEmpty) return;
    final books = {for (final it in chosen) it.book.title};
    final title = books.length == 1 ? books.single : null;
    ref.read(openSheetProvider)([
      for (final (:name, :game, side: _) in games)
        // All of them are from the same book then, and the sheet says which.
        (game: game, title: title == null ? name : null),
    ], title: title);
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: _filter,
    builder: (context, filter, _) {
      final l10n = AppLocalizations.of(context);
      final all = ref.watch(soughtDiagramsProvider);
      final found = [
        for (final it in all)
          if (it.matches(filter)) it,
      ];
      final selected = _selected;
      final chosen = [
        for (final it in all)
          if (selected?.contains(it.diagram.place) ?? false) it,
      ];
      return PopScope(
        canPop: selected == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _selected = null);
        },
        child: PageFrame(
          leading: IconButton(
            onPressed: () {
              if (selected != null) {
                setState(() => _selected = null);
              } else {
                context.pop();
              }
            },
            tooltip: selected == null ? l10n.backToBooks : l10n.cancel,
            icon: Icon(selected == null ? Icons.arrow_back : Icons.close),
          ),
          title: Text(
            selected == null ? l10n.documentDiagramSearch : l10n.studySelected(selected.length),
          ),
          actions: [
            if (selected != null)
              TextButton(
                onPressed: () =>
                    setState(() => _selected = {for (final it in found) it.diagram.place}),
                child: Text(l10n.documentSelectAll),
              )
            else if (found.isNotEmpty)
              TextButton.icon(
                onPressed: () => setState(() => _selected = {}),
                icon: const Icon(Icons.checklist),
                label: Text(l10n.documentSelect),
              ),
          ],
          bottom: chosen.isEmpty
              ? null
              : _ForChosen(
                  onKeep: () => unawaited(_keep(chosen)),
                  onSave: () => unawaited(_save(chosen)),
                  onPrint: () => _print(chosen),
                ),
          body: all.isEmpty
              ? const _Empty()
              : LayoutBuilder(
                  builder: (context, constraints) => _buildFound(
                    filter,
                    found,
                    columns: columnsIn(context, constraints.maxWidth, minWidth: _minTile, max: 6),
                  ),
                ),
        ),
      );
    },
  );

  Widget _buildFound(DiagramFilter filter, List<SoughtDiagram> found, {required int columns}) {
    final l10n = AppLocalizations.of(context);
    final rows = (found.length / columns).ceil();
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _Top(filter: _filter, search: _search, count: found.length),
        ),
        if (found.isEmpty)
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(l10n.documentNothingFound, textAlign: TextAlign.center),
            ),
          ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 24),
          sliver: SliverList.builder(
            itemCount: rows,
            itemBuilder: (_, row) => Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (var i = row * columns; i < (row + 1) * columns; i++)
                  Expanded(
                    child: i >= found.length
                        ? const SizedBox()
                        : _DiagramTile(
                            found[i],
                            key: ValueKey(found[i].diagram.place),
                            hasTitle: filter.document == null,
                            isSelected: _selected?.contains(found[i].diagram.place),
                            onTap: () => _selected == null
                                ? unawaited(_open(found[i].diagram.place))
                                : _toggle(found[i].diagram.place),
                            onLongPress: () => _toggle(found[i].diagram.place),
                          ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// The search, what was chosen about the diagrams, and how many there are.
class _Top extends ConsumerWidget {
  const _Top({required this.filter, required this.search, required this.count});

  final ValueNotifier<DiagramFilter> filter;
  final TextEditingController search;
  final int count;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = Theme.of(context).colorScheme;
    final book = switch (filter.value.document) {
      final id? => ref.watch(documentRowProvider(id))?.title,
      null => null,
    };
    final chosen = chosenIn(filter.value, l10n, book: book);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          TextField(
            controller: search,
            onChanged: (text) => filter.value = filter.value.copyWith(text: text.trim()),
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              labelText: l10n.documentSearchDiagrams,
              hintText: l10n.documentDiagramHint,
            ),
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                onPressed: () => unawaited(showDiagramFilter(context, filter)),
                style: chosen.isEmpty
                    ? null
                    : ButtonStyle(
                        backgroundColor: WidgetStatePropertyAll(colors.primaryContainer),
                        foregroundColor: WidgetStatePropertyAll(colors.onPrimaryContainer),
                        iconColor: WidgetStatePropertyAll(colors.onPrimaryContainer),
                      ),
                icon: const Icon(Icons.tune),
                label: Text(l10n.filtersSet(chosen.length)),
              ),
              for (final (:label, :without) in chosen)
                InputChip(
                  label: Text(label),
                  onDeleted: () => filter.value = without,
                  deleteButtonTooltipMessage: l10n.removeFilter,
                ),
            ],
          ),
          Semantics(
            liveRegion: true,
            child: Text(
              l10n.documentDiagramsFound(count),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        ],
      ),
    );
  }
}

class _DiagramTile extends StatelessWidget {
  const _DiagramTile(
    this.sought, {
    super.key,
    required this.hasTitle,
    required this.isSelected,
    required this.onTap,
    required this.onLongPress,
  });

  final SoughtDiagram sought;

  /// Whether to say from which book it is.
  final bool hasTitle;

  /// Null while the user does not choose.
  final bool? isSelected;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final SoughtDiagram(:diagram, :book, :opening) = sought;
    final Diagram(:note, :place) = diagram;
    final isSelected = this.isSelected;
    final page = l10n.documentPage(place.page);
    return AsButton(
      isSelected: isSelected,
      child: Semantics(
        label: [
          if (hasTitle) book.title,
          page,
          diagram.board.inWords(l10n),
          ?opening,
          ?note,
        ].join('. '),
        excludeSemantics: true,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: const BorderRadius.all(Radius.circular(12)),
          child: Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) => Stack(
                    children: [
                      MiniBoard(
                        fen: diagram.fen,
                        size: constraints.maxWidth,
                        orientation: diagram.bottom,
                      ),
                      if (isSelected != null)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: isSelected ? colors.primary : colors.surface,
                              shape: BoxShape.circle,
                              border: Border.all(color: colors.primary, width: 2),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(3),
                              child: Icon(
                                Icons.check,
                                size: 20,
                                color: isSelected ? colors.onPrimary : Colors.transparent,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                if (hasTitle)
                  Text(
                    book.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium,
                  ),
                Row(
                  spacing: 4,
                  children: [
                    Expanded(
                      child: Text(
                        page,
                        style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ),
                    if (diagram.isUnsure) Icon(Icons.question_mark, size: 16, color: colors.error),
                    if (note != null) Icon(Icons.edit_note, size: 18, color: colors.tertiary),
                  ],
                ),
                if (note ?? opening case final more?)
                  Text(
                    more,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What can be done with all that the user has chosen.
class _ForChosen extends StatelessWidget {
  const _ForChosen({required this.onKeep, required this.onSave, required this.onPrint});

  final VoidCallback onKeep;
  final VoidCallback onSave;
  final VoidCallback onPrint;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (icon, label, action) in [
              (Icons.collections_bookmark_outlined, l10n.documentKeepStudies, onKeep),
              (Icons.save_alt, l10n.saveGame, onSave),
              (Icons.print_outlined, l10n.sheetMake, onPrint),
            ])
              TextButton.icon(onPressed: action, icon: Icon(icon), label: Text(label)),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            spacing: 16,
            children: [
              Icon(Icons.image_search, size: 48, color: theme.colorScheme.primary),
              Text(
                AppLocalizations.of(context).documentNoDiagramsYet,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

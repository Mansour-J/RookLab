import 'package:dartchess/dartchess.dart' show Chess;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/books_screen.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/storage/book_table.dart';
import 'package:rooklab/storage/database.dart';

/// The contents of a book: all its games, and what to go on with.
class BookScreen extends ConsumerStatefulWidget {
  const BookScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<BookScreen> createState() => _BookScreenState();
}

class _BookScreenState extends ConsumerState<BookScreen> {
  final _search = TextEditingController();
  bool _onlyMarked = false;
  bool _onlyUnread = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Every word has to be somewhere, so that "carlsen 2013" finds what it should.
  List<BookGameRow> _matching(List<BookGameRow> games) {
    final words = _search.text.toLowerCase().split(RegExp(r'\s+')).where((it) => it.isNotEmpty);
    if (words.isEmpty && !_onlyMarked && !_onlyUnread) return games;
    return [
      for (final game in games)
        if ((!_onlyMarked || game.isMarked) && (!_onlyUnread || !game.isRead))
          if ([
                game.white,
                game.black,
                game.event,
                game.date,
                '${game.number}',
              ].nonNulls.join(' ').toLowerCase()
              case final text when words.every(text.contains))
            game,
    ];
  }

  /// A sheet with more would be a book itself.
  static const _mostOnSheet = 500;

  /// Makes a sheet of the positions among the games that are [shown].
  void _makeSheet(BookRow book, List<BookGameRow> shown) {
    final texts = BookTable(ref.read(databaseProvider)).readPositions(widget.id);
    final entries = <SheetEntry>[];
    for (final row in shown) {
      if (entries.length == _mostOnSheet) break;
      final text = texts[row.number];
      if (text == null) continue;
      try {
        final game = readBookGame(text).game;
        if (game.start.position != Chess.initial) entries.add((game: game.toStart(), title: null));
      } on GameTextException {
        // Nobody could solve that.
      }
    }
    if (entries.isNotEmpty) {
      ref.read(openSheetProvider)(entries, title: book.title);
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(AppLocalizations.of(context).sheetNoPositions)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final book = ref.watch(
      bookShelfProvider.select((books) => books.where((it) => it.id == widget.id).firstOrNull),
    );
    final games = book == null ? const <BookGameRow>[] : ref.watch(bookGamesProvider(widget.id));
    final shown = _matching(games);
    return PageFrame(
      width: PageWidth.text,
      leading: IconButton(
        onPressed: () => context.go('/books'),
        tooltip: l10n.backToBooks,
        icon: const Icon(Icons.arrow_back),
      ),
      title: Text(book?.title ?? l10n.destinationBooks),
      actions: [
        if (book != null && shown.isNotEmpty)
          MenuAnchor(
            menuChildren: [
              AsButton(
                child: MenuItemButton(
                  onPressed: () => _makeSheet(book, shown),
                  leadingIcon: const Icon(Icons.print_outlined),
                  child: Text(l10n.sheetMake),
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
      body: book == null
          ? Center(child: Text(l10n.bookGone))
          : CustomScrollView(
              slivers: [
                SliverToBoxAdapter(child: _top(l10n, book)),
                if (shown.isEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(_onlyMarked ? l10n.noMarkedGames : l10n.nothingFound),
                    ),
                  ),
                SliverList.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, index) => _GameTile(
                    shown[index],
                    isCurrent: shown[index].number == book.place,
                    onTap: () => context.go(bookLocation(widget.id, shown[index].number)),
                  ),
                ),
                const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
              ],
            ),
    );
  }

  Widget _top(AppLocalizations l10n, BookRow book) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: () => context.go(bookLocation(widget.id, book.place ?? 1)),
          icon: const Icon(Icons.auto_stories),
          label: Text(book.place == null ? l10n.startReading : l10n.continueReading(book.place!)),
        ),
        if (book.length > 1) ...[
          const SizedBox(height: 12),
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: l10n.searchBook,
              prefixIcon: const Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: Text(l10n.markedOnly),
                selected: _onlyMarked,
                onSelected: (isOn) => setState(() => _onlyMarked = isOn),
              ),
              FilterChip(
                label: Text(l10n.unreadOnly),
                selected: _onlyUnread,
                onSelected: (isOn) => setState(() => _onlyUnread = isOn),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _GameTile extends StatelessWidget {
  const _GameTile(this.game, {required this.isCurrent, required this.onTap});

  final BookGameRow game;

  /// Whether the user was here last.
  final bool isCurrent;

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (:title, :subtitle) = game.inWords(l10n);
    final result = game.result;
    return AsButton(
      isSelected: isCurrent,
      child: ListTile(
        onTap: onTap,
        selected: isCurrent,
        selectedColor: colors.onSecondaryContainer,
        selectedTileColor: colors.secondaryContainer,
        leading: SizedBox(
          width: MediaQuery.textScalerOf(context).scale(40),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerRight,
            child: Text('${game.number}', style: theme.textTheme.labelLarge),
          ),
        ),
        title: Text(title, style: TextStyle(fontWeight: game.isRead ? null : FontWeight.w700)),
        subtitle: subtitle == null && result == null
            ? null
            : Text([?subtitle, ?result?.replaceAll('1/2', '½').replaceAll('-', '–')].join(' · ')),
        trailing: game.isMarked || game.isRead
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (game.isMarked) Icon(Icons.star, size: 20, semanticLabel: l10n.gameIsMarked),
                  if (game.isRead)
                    Icon(
                      Icons.check,
                      size: 20,
                      color: colors.onSurfaceVariant,
                      semanticLabel: l10n.gameIsRead,
                    ),
                ],
              )
            : null,
      ),
    );
  }
}

extension BookGameWords on BookGameRow {
  /// Books write the title of a chapter where a game has its players or its event.
  ({String title, String? subtitle}) inWords(AppLocalizations l10n) {
    final tags = {'White': ?white, 'Black': ?black, 'Event': ?event, 'Date': ?date};
    final players = tags.players;
    final occasion = tags.occasion(l10n);
    return players == null
        ? (title: occasion ?? l10n.gameNumber(number), subtitle: null)
        : (title: players, subtitle: occasion);
  }
}

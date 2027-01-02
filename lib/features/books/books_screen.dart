import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/downloads/download_store.dart' show DownloadException;
import 'package:rooklab/downloads/download_words.dart';
import 'package:rooklab/downloads/small_file.dart';
import 'package:rooklab/features/books/add_book.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/diagrams_screen.dart';
import 'package:rooklab/features/books/document_tile.dart';
import 'package:rooklab/features/books/free_books.dart';
import 'package:rooklab/features/books/rename_dialog.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/book_table.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/report_storage_error.dart';

String bookLocation(String id, [int? number]) => ['/books/$id', ?number].join('/');

/// The books that the user has, and a way to add one.
class BooksScreen extends ConsumerStatefulWidget {
  const BooksScreen({super.key, required this.boardMenu});

  /// Leads to the board. The books do not know the feature that has it.
  final Widget boardMenu;

  @override
  ConsumerState<BooksScreen> createState() => _BooksScreenState();
}

class _BooksScreenState extends ConsumerState<BooksScreen> {
  /// What a book needs beside another one.
  static const _minBook = 360.0;

  /// From how many on a title is hard to find.
  static const _manyBooks = 5;

  final _search = TextEditingController();
  bool _isAdding = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final l10n = AppLocalizations.of(context);
    String? message;
    String? last;
    try {
      final files = await ref.read(chooseBooksProvider)();
      if (files.isEmpty || !mounted) return;
      setState(() => _isAdding = true);
      for (final file in files) {
        final added = await addBook(ref, file, l10n);
        if (!mounted) return;
        last = added.location;
        message = added.message ?? message;
      }
      if (files.length > 1) last = null;
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while adding a book');
      message = l10n.bookNotAdded;
    }
    _finish(message, last);
  }

  Future<void> _get(FreeBook book) async {
    final l10n = AppLocalizations.of(context);
    final shelf = ref.read(bookShelfProvider.notifier);
    setState(() => _isAdding = true);
    String? message;
    String? id;
    try {
      final bytes = await ref.read(getSmallFileProvider)(
        book.address,
        bytes: book.bytes,
        sha256Sum: book.sha256,
      );
      id = await shelf.add((name: book.title, bytes: bytes));
    } on DownloadException catch (error) {
      message = error.problem.inWords(l10n);
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while adding a free book');
      message = l10n.downloadNotSaved;
    }
    _finish(message, id == null ? null : bookLocation(id));
  }

  void _finish(String? message, String? toOpen) {
    if (!mounted) return;
    setState(() => _isAdding = false);
    if (message != null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    }
    if (toOpen != null) context.go(toOpen);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final books = ref.watch(bookShelfProvider);
    final shelf = [
      for (final book in books)
        (title: book.title, isPinned: book.isPinned, time: book.usedAt, tile: _Book(book)),
      for (final document in ref.watch(documentsProvider))
        (
          title: document.title,
          isPinned: document.isPinned,
          time: document.openedAt ?? document.addedAt,
          tile: DocumentTile(document),
        ),
    ]..sort((a, b) => a.isPinned == b.isPinned ? b.time.compareTo(a.time) : (a.isPinned ? -1 : 1));
    final words = _search.text.toLowerCase().split(RegExp(r'\s+'));
    final found = [
      for (final (:title, isPinned: _, time: _, :tile) in shelf)
        if (words.every(title.toLowerCase().contains)) tile,
    ];
    // Whoever has renamed a book sees it here again. Getting it then leads to the one on the shelf.
    final titles = {for (final book in books) book.title};
    final free = [
      for (final book in FreeBook.values)
        if (!titles.contains(book.title)) _FreeBook(book, onGet: _isAdding ? null : _get),
    ];
    return PageFrame(
      title: Text(l10n.destinationBooks),
      actions: [widget.boardMenu],
      top: _isAdding
          ? PreferredSize(
              preferredSize: const Size.fromHeight(4),
              child: LinearProgressIndicator(semanticsLabel: l10n.addingBook),
            )
          : null,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
        children: [
          if (ref.watch(isDatabaseTemporaryProvider)) const _NotKept(),
          if (shelf.isEmpty)
            _NoBooks(onAdd: _isAdding ? null : _add)
          else ...[
            if (shelf.length >= _manyBooks)
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
                child: TextField(
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    labelText: l10n.documentSearch,
                    prefixIcon: const Icon(Icons.search),
                  ),
                ),
              ),
            if (found.isEmpty)
              Padding(padding: const EdgeInsets.all(12), child: Text(l10n.nothingFound)),
            InColumns(minWidth: _minBook, children: found),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _isAdding ? null : _add,
                      icon: const Icon(Icons.library_add_outlined),
                      label: Text(l10n.addBook),
                    ),
                    if (ref.watch(documentsProvider).isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => unawaited(context.push(diagramsLocation())),
                        icon: const Icon(Icons.image_search),
                        label: Text(l10n.documentSearchDiagrams),
                      ),
                  ],
                ),
              ),
            ),
          ],
          if (free.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 24, 12, 4),
              child: Semantics(
                header: true,
                child: Text(l10n.freeBooks, style: Theme.of(context).textTheme.titleMedium),
              ),
            ),
          InColumns(minWidth: _minBook, children: free),
        ],
      ),
    );
  }
}

class _NotKept extends StatelessWidget {
  const _NotKept();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 12),
    child: Notice.error(AppLocalizations.of(context).gamesNotOpened),
  );
}

class _NoBooks extends StatelessWidget {
  const _NoBooks({required this.onAdd});

  final VoidCallback? onAdd;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              Icon(Icons.menu_book, size: 48, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(l10n.booksEmpty, textAlign: TextAlign.center, style: theme.textTheme.bodyLarge),
              const SizedBox(height: 24),
              FilledButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.library_add_outlined),
                label: Text(l10n.addBook),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A book that is not on the shelf yet, but can be had.
class _FreeBook extends StatelessWidget {
  const _FreeBook(this.book, {required this.onGet});

  final FreeBook book;
  final void Function(FreeBook)? onGet;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final onGet = this.onGet;
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(book.title, style: theme.textTheme.titleMedium),
                const SizedBox(height: 2),
                Text([book.author, ?book.year].join(', '), style: quiet),
                const SizedBox(height: 4),
                Text(switch (book) {
                  FreeBook.chessFundamentals => l10n.aboutChessFundamentals,
                  FreeBook.blueBook => l10n.aboutBlueBook,
                  FreeBook.famousGames => l10n.aboutFamousGames,
                }),
                const SizedBox(height: 4),
                Text(
                  [
                    l10n.bookGames(book.games),
                    l10n.bookSize((book.bytes / 1024).round()),
                    book.licence ?? l10n.publicDomain,
                  ].join(' · '),
                  style: quiet,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          OutlinedButton(
            onPressed: onGet == null ? null : () => onGet(book),
            child: Text(l10n.getBook, semanticsLabel: l10n.getThisBook(book.title)),
          ),
        ],
      ),
    );
  }
}

class _Book extends ConsumerWidget {
  const _Book(this.book);

  final BookRow book;

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final title = await askForTitle(context, book.title);
    if (title == null || !context.mounted) return;
    ref.read(bookShelfProvider.notifier).rename(book.id, title);
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final isSure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.removeBookQuestion(book.title)),
        scrollable: true,
        content: Text(l10n.explainRemoveBook),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l10n.removeBook)),
        ],
      ),
    );
    if ((isSure ?? false) && context.mounted) ref.read(bookShelfProvider.notifier).delete(book.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = Accent.values[book.title.hashCode % Accent.values.length];
    return Row(
      children: [
        Expanded(
          child: AsButton(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: AppTheme.cardRadius,
                onTap: () => context.go(bookLocation(book.id)),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  child: Row(
                    children: [
                      AccentIcon(Icons.menu_book_outlined, accent: accent),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            BookTitle(book.title, isPinned: book.isPinned),
                            const SizedBox(height: 2),
                            Text(
                              book.read == 0
                                  ? l10n.bookGames(book.length)
                                  : l10n.bookProgress(book.read, book.length),
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            if (book.read > 0) ...[
                              const SizedBox(height: 8),
                              ExcludeSemantics(
                                child: LinearProgressIndicator(
                                  value: book.read / book.length,
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
        MenuAnchor(
          menuChildren: [
            PinItem(
              isPinned: book.isPinned,
              onPressed: () =>
                  ref.read(bookShelfProvider.notifier).setPinned(book.id, isPinned: !book.isPinned),
            ),
            for (final (icon, label, action) in [
              (Icons.edit_outlined, l10n.renameBook, _rename),
              (Icons.delete_outline, l10n.removeBook, _remove),
            ])
              AsButton(
                child: MenuItemButton(
                  onPressed: () => unawaited(action(context, ref)),
                  leadingIcon: Icon(icon),
                  child: Text(label),
                ),
              ),
          ],
          builder: (context, menu, _) => IconButton(
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            tooltip: '${l10n.moreActions}: ${book.title}',
            icon: const Icon(Icons.more_vert),
          ),
        ),
      ],
    );
  }
}

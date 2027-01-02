import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/books_screen.dart';
import 'package:rooklab/features/books/document_tile.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/files.dart';

/// Puts a file on the shelf, whatever kind of book it is. Returns where to read it, if it is one, and what there is to
/// say about it.
Future<({String? location, String? message})> addBook(
  WidgetRef ref,
  ChosenBook file,
  AppLocalizations l10n,
) async {
  final shelf = ref.read(bookShelfProvider.notifier);
  final hadBefore = {for (final book in ref.read(bookShelfProvider)) book.id};
  try {
    if (await ref.read(documentsProvider.notifier).add(file) case (:final id, :final isNew)) {
      return (location: documentLocation(id), message: isNew ? null : l10n.bookIsHere);
    }
  } on DocumentException catch (error) {
    return (location: null, message: error.problem.inWords(l10n));
  }
  final bytes = BytesBuilder(copy: false);
  await file.open().forEach(bytes.add);
  final id = await shelf.add((name: file.name, bytes: bytes.takeBytes()));
  if (id == null) return (location: null, message: l10n.notABook);
  return (location: bookLocation(id), message: hadBefore.contains(id) ? l10n.bookIsHere : null);
}

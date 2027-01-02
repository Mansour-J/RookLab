import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/features/books/diagram_traits.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/document_table.dart';
import 'package:rooklab/training/openings.dart';

/// How the pieces that somebody looks for have to be in a diagram.
enum PositionMatch {
  /// These pieces, and no others.
  exact,

  /// These pieces on these squares. Others may be there too.
  onSquares,

  /// At least as many of each kind, wherever they are.
  anywhere,
}

typedef SoughtPieces = ({Board board, PositionMatch match});

/// Which diagrams somebody wants to see.
final class DiagramFilter {
  const DiagramFilter({
    this.text = '',
    this.document,
    this.pieces,
    this.opening,
    this.phase,
    this.themes = const {},
    this.hasNote = false,
    this.isUnsure = false,
  });

  /// Words in the title of the book, in the note or in the name of the opening.
  final String text;

  /// The identifier of a book.
  final String? document;
  final SoughtPieces? pieces;

  /// What the opening is called, without the variation.
  final String? opening;
  final DiagramPhase? phase;

  /// A diagram has to have all of them.
  final Set<DiagramTheme> themes;
  final bool hasNote;

  /// Whether to show only what the eyes were not sure of.
  final bool isUnsure;

  DiagramFilter copyWith({
    String? text,
    String? Function()? document,
    SoughtPieces? Function()? pieces,
    String? Function()? opening,
    DiagramPhase? Function()? phase,
    Set<DiagramTheme>? themes,
    bool? hasNote,
    bool? isUnsure,
  }) => DiagramFilter(
    text: text ?? this.text,
    document: document == null ? this.document : document(),
    pieces: pieces == null ? this.pieces : pieces(),
    opening: opening == null ? this.opening : opening(),
    phase: phase == null ? this.phase : phase(),
    themes: themes ?? this.themes,
    hasNote: hasNote ?? this.hasNote,
    isUnsure: isUnsure ?? this.isUnsure,
  );
}

/// A diagram with what one can look for.
final class SoughtDiagram {
  SoughtDiagram(this.diagram, {required this.book, this.opening});

  final Diagram diagram;
  final DocumentRow book;

  /// The name of the opening, if this very position has one.
  final String? opening;

  /// Worked out only when somebody asks for it. There can be thousands of diagrams.
  late final DiagramTraits traits = traitsOf(diagram);

  late final String _text = [book.title, ?opening, ?diagram.note].join(' ').toLowerCase();

  bool matches(DiagramFilter filter) {
    final DiagramFilter(:document, :pieces, :phase, :themes) = filter;
    return (document == null || document == book.id) &&
        (!filter.hasNote || diagram.note != null) &&
        (!filter.isUnsure || diagram.isUnsure) &&
        (filter.opening == null || familyOf(opening) == filter.opening) &&
        filter.text.toLowerCase().split(RegExp(r'\s+')).every(_text.contains) &&
        (pieces == null || _hasPieces(pieces)) &&
        (phase == null || traits.phase == phase) &&
        (themes.isEmpty || traits.themes.containsAll(themes));
  }

  bool _hasPieces(SoughtPieces sought) {
    final board = diagram.board;
    return switch (sought.match) {
      PositionMatch.exact => board == sought.board,
      PositionMatch.onSquares => sought.board.pieces.every((it) => board.pieceAt(it.$1) == it.$2),
      PositionMatch.anywhere => Side.values.every(
        (side) => Role.values.every(
          (role) => board.piecesOf(side, role).size >= sought.board.piecesOf(side, role).size,
        ),
      ),
    };
  }
}

/// `Ruy Lopez` of `Ruy Lopez: Berlin Defense`.
String? familyOf(String? opening) => opening?.split(':').first;

/// The names of the openings by where the pieces are. Nobody knows from a picture whose turn it is, or who can castle.
final _openingNamesProvider = Provider<Map<String, String>>((ref) {
  final names = ref.watch(openingBookProvider).value?.namesByPosition ?? const {};
  return {
    for (final MapEntry(key: position, value: name) in names.entries)
      position.split(' ').first: name,
  };
});

/// The diagrams of all books on the shelf: those of the book that was read last first, and in the order of the pages.
///
/// What changes on a page of a book does not change this. Whoever comes back from one reads it again.
final soughtDiagramsProvider = Provider.autoDispose<List<SoughtDiagram>>((ref) {
  final names = ref.watch(_openingNamesProvider);
  final diagrams = <String, List<Diagram>>{};
  final table = DocumentTable(ref.watch(databaseProvider));
  for (final row in table.readDiagrams()) {
    if (row.fen.isNotEmpty) (diagrams[row.place.document] ??= []).add(Diagram(row));
  }
  return [
    for (final book in ref.watch(documentsProvider))
      for (final diagram in diagrams[book.id] ?? const <Diagram>[])
        SoughtDiagram(diagram, book: book, opening: names[diagram.fen.split(' ').first]),
  ];
});

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/board_marks.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';

import 'app.dart';

/// As if the user had turned these on.
void storeMarks(Iterable<MarkKind> kinds, Iterable<MarkPlace> places) => storePreferences({
  'marks.kinds': kinds.where((it) => it != MarkKind.bestMove).map((it) => it.name).join(','),
  'marks.places': places.map((it) => it.name).join(','),
  if (kinds.contains(MarkKind.bestMove)) 'engine.threat': 'shown',
});

extension MarksTester on WidgetTester {
  BoardMarks get marks => widget<BoardView>(find.byType(BoardView)).marks;

  /// The squares with a sign.
  Set<String> get marked => {for (final square in marks.signs.keys) square.name};

  List<String> get arrows => [
    for (final (:from, :to, color: _) in marks.moves) '${from.name}${to.name}',
  ];

  /// What a screen reader says about the board.
  String get boardInWords => getSemantics(find.byType(BoardView)).label;
}

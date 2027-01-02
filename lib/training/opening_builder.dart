import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';

/// How well the opening in a study is prepared. Null while the book is loading, and for a study that is not about an
/// opening.
final studyCoverageProvider = Provider.autoDispose.family<Coverage?, String>((ref, id) {
  final study = ref.watch(studyProvider(id));
  final book = ref.watch(openingBookProvider).value;
  if (book == null || study == null || study.cards != CardKind.opening) return null;
  return Coverage.of(
    Repertoire(study.side, study.game),
    book,
    oneIn: ref.watch(repertoireLimitProvider),
  );
});

const _mostReplies = 5;
const _leastShare = 0.05;

/// The moves that people play most in the position on the board and that [game] does not have yet, the most frequent one
/// first. At most so many that nobody has to learn what hardly ever comes up.
List<Move> missingReplies(Game game, OpeningBook book) {
  final position = game.position;
  final known = {for (final child in game.current.children) child.move};
  return [
    for (final (:move, :share) in Coverage.repliesIn(book, position).take(_mostReplies))
      if (share >= _leastShare)
        if (position.parseSan(move.san) case final move? when !known.contains(move)) move,
  ];
}

/// Adds [moves] as variations, and stays where it is.
Game withReplies(Game game, Iterable<Move> moves) {
  final path = game.path;
  return moves.fold(game, (game, move) => game.goAlong(path).play(move)).goAlong(path);
}

/// The studies about openings in the form of repertoires, so that games can be compared with them.
final openingStudiesProvider = Provider<List<SavedRepertoire>>(
  (ref) => [
    for (final study in ref.watch(studiesProvider))
      if (study.cards == CardKind.opening)
        (id: study.id, name: study.name, repertoire: Repertoire(study.side, study.game)),
  ],
);

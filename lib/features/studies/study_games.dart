import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/played_move.dart';
import 'package:rooklab/chess/position_key.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/find_games.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/played_games.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/training/repertoire.dart' show positionName;

/// A move with which games of the user left a study.
typedef LeftStudy = ({
  /// Where it was played, and how the study leads there.
  GameNode node,
  List<MoveNode> moves,

  /// Such as `Nf3`.
  String san,

  /// In how many games.
  int games,

  /// What the study has instead. Null for a move of the other side, to which it has no answer.
  MoveNode? expected,
});

/// Where the games of the user left the opening in a study, the most frequent first.
final leftStudyProvider = Provider.autoDispose.family<List<LeftStudy>, String>((ref, id) {
  final study = ref.watch(studyProvider(id));
  if (study == null) return const [];
  final left = <LeftStudy>[];
  final seen = <String>{};
  var level = <({GameNode node, List<MoveNode> moves})>[(node: study.game.start, moves: const [])];
  // The first moves come before the later ones, which hardly any game reaches.
  while (level.isNotEmpty && seen.length < _mostPositions) {
    final next = <({GameNode node, List<MoveNode> moves})>[];
    for (final (:node, :moves) in level) {
      final position = node.position;
      // Where the study ends, a game does not leave it.
      if (node.children.isEmpty || !seen.add(positionName(position))) continue;
      final known = {for (final child in node.children) child.san};
      final found = ref
          .watch(foundGamesProvider((group: const UserGames(), position: positionKey(position))))
          .where((it) => it.played.side == study.side);
      for (final move in found.movesIn(position)) {
        if (known.contains(move.san)) continue;
        left.add((
          node: node,
          moves: moves,
          san: move.san,
          games: move.games,
          expected: position.turn == study.side ? node.children.first : null,
        ));
      }
      next.addAll([
        for (final child in node.children) (node: child, moves: [...moves, child]),
      ]);
    }
    level = next;
  }
  return left..sort((a, b) => b.games.compareTo(a.games));
});

/// Each of them is looked up in the games.
const _mostPositions = 400;

/// Shows where the games of the user left the opening in a [study], and leads to them.
class StudyGames extends ConsumerWidget {
  const StudyGames(this.study, {super.key});

  final Study study;

  /// What happened once among very many others is not worth a line.
  static const _most = 8;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final left = ref.watch(leftStudyProvider(study.id));
    if (left.isEmpty) return Text(l10n.studyGamesNone);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (:node, :moves, :san, :games, :expected) in left.take(_most))
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              expected == null
                  ? l10n.studyGamesOther(san.withFigurines)
                  : l10n.studyGamesOwn(san.withFigurines, expected.figurine),
            ),
            subtitle: moves.isEmpty ? null : Text(l10n.studyGamesAfter(_line(moves))),
            trailing: Text(l10n.studyGamesCount(games)),
            onTap: () => ref.read(findGamesProvider)(
              node.position.playUnchecked(node.position.parseSan(san)!),
              group: const UserGames(),
              where: (game) => game.side == study.side,
            ),
          ),
      ],
    );
  }

  /// Such as `1. e4 e5 2. Nf3`.
  static String _line(List<MoveNode> moves) => [
    for (final (index, move) in moves.indexed)
      index == 0 || move.side == Side.white ? move.numberedFigurine : move.figurine,
  ].join(' ');
}

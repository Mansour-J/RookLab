import 'package:dartchess/dartchess.dart' show Position, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/exercises/practice_view.dart';
import 'package:rooklab/insights/insights.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/game_report.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/training/open_opening.dart';
import 'package:rooklab/training/openings.dart';

/// What there is to see at an [Occurrence].
typedef Moment = ({
  /// The move that is meant. Null at the start of a game.
  ReviewedMove? move,
  EngineLimit limit,

  /// That of the player whose games these are, and that of the user if they played it.
  Side side,
  Side? user,
  String? players,

  /// As in PGN.
  String? date,

  /// Where the user could play on.
  Position position,
});

/// Only read when it comes into sight.
final momentProvider = Provider.autoDispose.family<Moment?, (Occurrence, Side)>((ref, key) {
  final (occurrence, side) = key;
  final game = ref.read(gameLibraryProvider.notifier).read(occurrence.game);
  if (game == null || game.analysis == null) return null;
  final report = GameReport(game.game, game.analysis!);
  final move = occurrence.ply == 0 ? null : report.moves.elementAtOrNull(occurrence.ply - 1);
  return (
    move: move,
    limit: report.limit,
    side: side,
    user: game.row.userSide,
    players: game.game.tags.players,
    date: game.row.date,
    position: move?.node.position ?? game.game.start.position,
  );
});

extension TopicWork on Topic {
  /// Whether there was something better to play at each of its moments.
  bool get isAboutMistakes => switch (this) {
    Strength() || Finding.unconverted || Finding.resigned => false,
    IdeaTopic(:final use) => use != IdeaUse.taken,
    _ => true,
  };

  /// Whether the user can learn from playing on.
  bool get isToPlayOn => this == Finding.unconverted || this == Finding.resigned;
}

/// What helps against a [finding]: the words on a button, and what it does. Null if there is nothing.
({String label, VoidCallback start})? workOn(
  BuildContext context,
  WidgetRef ref, {
  required GameGroup group,
  required Finding finding,
}) {
  final l10n = AppLocalizations.of(context);
  final insights = ref.watch(insightsProvider(group));
  switch (finding) {
    case Finding.oneMistake || Finding.missedMates || Finding.hurry || Finding.weakPart:
      return (
        label: l10n.practiseThese,
        start: () => practise(context, ref, group: group, topic: finding),
      );
    case Finding.opening:
      final key = insights.weakOpening?.key;
      final opening = key == null ? null : ref.watch(openingBookProvider).value?.named(key.name);
      if (opening == null) return null;
      return (
        label: l10n.openThisOpening,
        start: () => ref.read(openOpeningProvider)(opening, key!.side),
      );
    case Finding.unconverted || Finding.resigned:
      final sides = {for (final game in insights.games) game.row.id: game.side};
      return (
        label: l10n.playOneOn,
        start: () {
          // The latest come first.
          for (final occurrence in insights.of(finding)) {
            final moment = ref.read(momentProvider((occurrence, sides[occurrence.game]!)));
            if (moment != null && moment.position.hasSomeLegalMoves) {
              return ref.read(playFromProvider)(moment.position, moment.side);
            }
          }
        },
      );
  }
}

/// As many as one can do in one go.
const _maxPractice = 10;

/// Lets the user find something better at the moments that [topic] is about. Closing it leads back to where it was
/// opened.
void practise(
  BuildContext context,
  WidgetRef ref, {
  required GameGroup group,
  required Topic topic,
}) {
  final l10n = AppLocalizations.of(context);
  final insights = ref.read(insightsProvider(group));
  final sides = {for (final game in insights.games) game.row.id: game.side};
  final moments = <PracticeMoment>[];
  for (final occurrence in insights.of(topic)) {
    if (moments.length == _maxPractice) break;
    if (ref.read(momentProvider((occurrence, sides[occurrence.game]!)))
        case (
          move: final move?,
          :final limit,
          :final players,
          :final user,
          side: _,
          date: _,
          position: _,
        )
        when move.judgement != null) {
      moments.add((
        move: move,
        limit: limit,
        gameId: occurrence.game,
        title: players ?? l10n.game,
        ply: occurrence.ply,
        user: user,
      ));
    }
  }
  if (moments.isEmpty) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.noMistakes)));
    return;
  }
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (context) => PracticeView(moments: moments, onClose: () => Navigator.pop(context)),
    ),
  );
}

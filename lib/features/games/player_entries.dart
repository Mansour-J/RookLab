import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/game_day.dart';
import 'package:rooklab/chess/game_outcome.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/played_games.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/storage/game_table.dart';

/// A game of a player: in the library, on the site, or both.
final class PlayerEntry {
  PlayerEntry({this.online, this.row, this.account, required this.side, required this.date})
    : assert(online != null || row != null, 'It has to be somewhere');

  final OnlineGame? online;
  final GameRow? row;

  /// Whose games on the site it is one of.
  final GamesOfPlayer? account;

  /// The side that the player had, if that is known.
  final Side? side;

  /// As in PGN. Empty if it is not known.
  final String date;

  /// Stays the same when a game of the site comes into the library, and when it is deleted there.
  String get key => online?.link ?? row!.id;

  late final GameSpeed? speed = online?.speed ?? GameSpeed.of(row?.timeControl);

  /// As in PGN.
  String get result => online?.result ?? row!.result;

  GameOutcome? get outcome => GameOutcome.of(result, side);

  /// What a search looks through.
  late final String _text = [
    online?.white.name ?? row?.white ?? '',
    online?.black.name ?? row?.black ?? '',
    row?.event ?? '',
  ].join(' ').toLowerCase();

  /// Whether each word of [search] is in it.
  bool matches(String search) => search.toLowerCase().split(' ').every(_text.contains);

  bool isLetThroughBy(InsightFilter filter, {required String firstDate}) =>
      filter.lets(side: side, speed: speed, date: date, firstDate: firstDate, outcome: outcome);
}

/// All games of a group that are known: those of the library, and what the sites have said. The latest are first. Asks
/// no site for anything.
///
/// The other games stay in the order in which they came, because files can have games of any time.
final playerEntriesProvider = Provider.autoDispose.family<List<PlayerEntry>, GameGroup>((
  ref,
  group,
) {
  final online = [
    for (final account in ref.watch(accountsProvider(group)))
      if (ref.watch(playerGamesProvider(account).exists))
        for (final game in ref.watch(playerGamesProvider(account).select((it) => it.games)))
          (account: account, game: game),
  ]..sort((a, b) => b.game.playedAt.compareTo(a.game.playedAt));
  final library = ref.watch(groupedGamesProvider(group));
  final byLink = {for (final game in library) ?game.row.link: game.row};
  final onlineLinks = {for (final (:game, account: _) in online) game.link};
  final entries = [
    for (final (:game, :account) in online)
      PlayerEntry(
        online: game,
        row: byLink[game.link],
        account: account,
        side: game.sideOf(account.name),
        date: pgnDay(game.playedAt),
      ),
    for (final (:row, :side) in library)
      if (!onlineLinks.contains(row.link))
        PlayerEntry(row: row, side: side, date: _knownDate(row.date)),
  ];
  if (group is OtherGames) return entries;
  // Those of one day stay in the order that they have. Only the sites say at what time a game was played.
  final order = [for (var i = 0; i < entries.length; i++) i]
    ..sort(
      (a, b) => switch (entries[b].date.compareTo(entries[a].date)) {
        0 => a.compareTo(b),
        final byDate => byDate,
      },
    );
  return [for (final index in order) entries[index]];
});

/// Files write a question mark for what they do not know. A game without a year is as good as one without a date.
String _knownDate(String? date) => date == null || date.startsWith('?') ? '' : date;

/// The ratings in all games of a group that are known, as in [ratingsInGamesProvider]. What a site has just said about
/// its games counts too, although they are not kept.
final knownRatingsProvider = Provider.autoDispose.family<List<RatingLine>, GameGroup>((ref, group) {
  final lines = <(GamesOfPlayer, GameSpeed), Map<DateTime, int>>{};
  // The latest come first, and the last one of a day counts.
  for (final PlayerEntry(:online, :account, :speed, :side, :date) in ref.watch(
    playerEntriesProvider(group),
  )) {
    final rating = side == null ? null : online?[side].rating;
    final day = DateTime.tryParse('${date.replaceAll('.', '-')}T00:00Z');
    if ((account, speed, rating, day) case (
      final account?,
      final speed?,
      final rating?,
      final day?,
    )) {
      (lines[(account, speed)] ??= {}).putIfAbsent(day, () => rating);
    }
  }
  for (final (:account, :speed, :points) in ref.watch(ratingsInGamesProvider(group))) {
    for (final (:day, :rating) in points) {
      (lines[(account, speed)] ??= {}).putIfAbsent(day, () => rating);
    }
  }
  return [
    for (final account in ref.watch(accountsProvider(group)))
      for (final speed in GameSpeed.values)
        if (lines[(account, speed)] case final points?)
          (
            account: account,
            speed: speed,
            points: [
              for (final MapEntry(key: day, value: rating) in points.entries)
                (day: day, rating: rating),
            ]..sort((a, b) => a.day.compareTo(b.day)),
          ),
  ];
});

/// How strong a player is at the moment, for each account and each speed. What they play most comes first.
typedef CurrentRating = ({GamesOfPlayer account, GameSpeed speed, int rating});

final currentRatingsProvider = Provider.autoDispose.family<List<CurrentRating>, GameGroup>((
  ref,
  group,
) {
  final found = <(GamesOfPlayer, GameSpeed), ({int rating, int games})>{};
  // The latest come first.
  for (final PlayerEntry(:online, :account, :speed, :side) in ref.watch(
    playerEntriesProvider(group),
  )) {
    if ((account, speed, side == null ? null : online?[side].rating) case (
      final account?,
      final speed?,
      final rating?,
    )) {
      final before = found[(account, speed)];
      found[(account, speed)] = (rating: before?.rating ?? rating, games: (before?.games ?? 0) + 1);
    }
  }
  final accounts = ref.watch(accountsProvider(group));
  final asked = {for (final (account, _) in found.keys) account};
  // Without the site, the games that are kept know it too.
  if (asked.length < accounts.length) {
    for (final (:account, :speed, :points) in ref.watch(ratingsInGamesProvider(group))) {
      if (asked.contains(account)) continue;
      found[(account, speed)] = (rating: points.last.rating, games: points.length);
    }
  }
  final byGames = found.entries.toList()..sort((a, b) => b.value.games.compareTo(a.value.games));
  return [
    for (final MapEntry(key: (account, speed), value: (:rating, games: _)) in byGames)
      (account: account, speed: speed, rating: rating),
  ];
});

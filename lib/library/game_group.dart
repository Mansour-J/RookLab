import 'package:clock/clock.dart';
import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/people_table.dart';

/// Games in the library that belong together, because they are about the same person.
sealed class GameGroup {
  const GameGroup();
}

/// All games of which the user has said which side they played, wherever that was.
final class UserGames extends GameGroup {
  const UserGames();
}

/// The games of a player on one of the sites.
final class GamesOfPlayer extends GameGroup {
  const GamesOfPlayer(this.site, this.name);

  final GameSite site;

  /// The sites do not mind upper case, and neither does [==].
  final String name;

  /// The side that the player had in a game, or null if it is not one of theirs.
  Side? sideIn(GameRow row) {
    if (!(row.link?.startsWith(site.address) ?? false)) return null;
    final wanted = name.toLowerCase();
    if (row.white?.toLowerCase() == wanted) return Side.white;
    if (row.black?.toLowerCase() == wanted) return Side.black;
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is GamesOfPlayer &&
      other.site == site &&
      other.name.toLowerCase() == name.toLowerCase();

  @override
  int get hashCode => Object.hash(site, name.toLowerCase());
}

/// The games of somebody with several accounts, whoever that is: see `peopleProvider`.
final class GamesOfPerson extends GameGroup {
  const GamesOfPerson(this.id);

  final String id;

  @override
  bool operator ==(Object other) => other is GamesOfPerson && other.id == id;

  @override
  int get hashCode => id.hashCode;
}

/// The games of none of the players that are known: from files, or against the computer.
final class OtherGames extends GameGroup {
  const OtherGames();
}

/// The [side] is that of the person whom the group is about, if it is known.
typedef GroupedGame = ({GameRow row, Side? side});

/// The players that the user has added.
final knownPlayersProvider = Provider<List<GamesOfPlayer>>((ref) {
  final sites = GameSite.values.asNameMap();
  return [
    for (final player in ref.watch(playersProvider))
      if (sites[player.site] case final site?) GamesOfPlayer(site, player.name),
  ];
});

/// Which accounts belong to the same person. Kept only on this device, and in backups.
final peopleProvider = NotifierProvider<People, List<PersonRow>>(People.new);

class People extends Notifier<List<PersonRow>> {
  PeopleTable get _table => PeopleTable(ref.read(databaseProvider));

  @override
  List<PersonRow> build() {
    ref.watch(restoredProvider);
    return PeopleTable(ref.watch(databaseProvider)).readAll();
  }

  /// From now on, [accounts] belong to one person. Returns that person.
  GamesOfPerson join(List<GamesOfPlayer> accounts) {
    final person = newId();
    _set(accounts, person);
    return GamesOfPerson(person);
  }

  /// From now on, [accounts] have nothing to do with each other.
  void separate(List<GamesOfPlayer> accounts) => _set(accounts, null);

  void _set(List<GamesOfPlayer> accounts, String? person) {
    _table.set(
      [for (final account in accounts) (site: account.site.name, name: account.name)],
      person,
      at: clock.now(),
    );
    state = _table.readAll();
  }
}

/// The accounts of everybody who has several, by the person. An account of the user is not among them, because the
/// games of all of those are together in [UserGames].
final accountsOfPeopleProvider = Provider<Map<GamesOfPerson, List<GamesOfPlayer>>>((ref) {
  final rows = ref.watch(peopleProvider);
  final sites = GameSite.values.asNameMap();
  final people = <GamesOfPerson, List<GamesOfPlayer>>{};
  for (final player in ref.watch(playersProvider)) {
    if (player.isUser) continue;
    final person = rows
        .where((it) => it.site == player.site && it.name.toLowerCase() == player.name.toLowerCase())
        .firstOrNull;
    if ((person, sites[player.site]) case (final person?, final site?)) {
      people
          .putIfAbsent(GamesOfPerson(person.person), () => [])
          .add(GamesOfPlayer(site, player.name));
    }
  }
  // Somebody may have forgotten the others.
  return people..removeWhere((_, accounts) => accounts.length < 2);
});

/// The accounts whose games a group has. There are none if it is not about anybody.
final accountsProvider = Provider.autoDispose.family<List<GamesOfPlayer>, GameGroup>((ref, group) {
  switch (group) {
    case GamesOfPlayer():
      return [group];
    case GamesOfPerson():
      return ref.watch(accountsOfPeopleProvider)[group] ?? const [];
    case UserGames():
      final sites = GameSite.values.asNameMap();
      return [
        for (final player in ref.watch(playersProvider))
          if ((player.isUser, sites[player.site]) case (true, final site?))
            GamesOfPlayer(site, player.name),
      ];
    case OtherGames():
      return const [];
  }
});

/// What the person whom a group is about is called. Null for the user, and for the games of nobody in particular.
final groupNameProvider = Provider.autoDispose.family<String?, GameGroup>((ref, group) {
  switch (group) {
    case GamesOfPlayer(:final site, :final name):
      final row = ref.watch(playersProvider).find(site, name);
      return row == null ? name : (row.isUser ? null : row.name);
    case GamesOfPerson():
      final names = <String, String>{
        for (final GamesOfPlayer(:name) in ref.watch(accountsProvider(group)).reversed)
          name.toLowerCase(): name,
      };
      return names.isEmpty ? null : names.values.toList().reversed.join(' / ');
    case UserGames() || OtherGames():
      return null;
  }
});

/// The person whom an account belongs to, or else the account itself.
final wholePersonProvider = Provider.autoDispose.family<GameGroup, GamesOfPlayer>(
  (ref, player) =>
      ref
          .watch(accountsOfPeopleProvider)
          .entries
          .where((it) => it.value.contains(player))
          .firstOrNull
          ?.key ??
      player,
);

/// The games of a group, the newest first.
final groupedGamesProvider = Provider.autoDispose.family<List<GroupedGame>, GameGroup>((
  ref,
  group,
) {
  final rows = ref.watch(gameLibraryProvider);
  switch (group) {
    case UserGames():
      return [
        for (final row in rows)
          if (row.userSide case final side?) (row: row, side: side),
      ];
    case GamesOfPlayer():
      return [
        for (final row in rows)
          if (group.sideIn(row) case final side?) (row: row, side: side),
      ];
    case GamesOfPerson():
      final accounts = ref.watch(accountsProvider(group));
      return [
        for (final row in rows)
          if (accounts.map((it) => it.sideIn(row)).nonNulls.firstOrNull case final side?)
            (row: row, side: side),
      ];
    case OtherGames():
      final players = ref.watch(knownPlayersProvider);
      return [
        for (final row in rows)
          if (groupOf(row, players) is OtherGames) (row: row, side: row.userSide),
      ];
  }
});

/// The first of the [players] who played a game, or the other games.
GameGroup groupOf(GameRow row, List<GamesOfPlayer> players) =>
    players.where((player) => player.sideIn(row) != null).firstOrNull ?? const OtherGames();

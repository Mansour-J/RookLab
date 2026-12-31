import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/game_source.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/player_picture.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// What has been loaded of the games of a player.
final class PlayerGames {
  const PlayerGames({
    this.games = const [],
    this.next,
    this.isLoading = false,
    this.hasLoaded = false,
    this.problem,
    this.isAboutOlder = false,
  });

  /// The latest first.
  final List<OnlineGame> games;

  /// Where older games are, if there are any.
  final String? next;

  final bool isLoading;
  final bool hasLoaded;

  /// Why the last attempt to load something failed.
  final OnlineProblem? problem;

  /// Whether that attempt was for older games, and not for new ones.
  final bool isAboutOlder;
}

/// The games of a player, for as long as the app is open.
final playerGamesProvider =
    NotifierProvider.family<PlayerGamesController, PlayerGames, GamesOfPlayer>(
      PlayerGamesController.new,
    );

/// Asks the sites for new games of everybody whom a group is about. With `UserGames`, those are all accounts of the user.
final lookForGamesProvider = Provider<void Function(GameGroup group)>(
  (ref) => (group) {
    for (final account in ref.read(accountsProvider(group))) {
      final games = playerGamesProvider(account);
      // The first look at them asks the site already.
      if (!ref.read(games.exists)) {
        ref.read(games);
      } else if (!ref.read(games).isLoading) {
        unawaited(ref.read(games.notifier).refresh());
      }
    }
  },
);

/// The same for the user, when they open the page about their games. They did not ask for it with a button, so it does
/// not ask a site again that was asked a short time ago, whatever the answer was.
final lookQuietlyProvider = Provider<void Function()>(
  (ref) => () {
    final now = ref.read(clockProvider)();
    for (final account in ref.read(accountsProvider(const UserGames()))) {
      final games = playerGamesProvider(account);
      if (!ref.read(games.exists)) {
        ref.read(games);
      } else if (ref.read(games.notifier).lookedAt case final lookedAt?
          when !ref.read(games).isLoading && now.difference(lookedAt) >= quietTime) {
        unawaited(ref.read(games.notifier).refresh());
      }
    }
  },
);

/// How long a site is left alone after it was asked for the games of the user.
const quietTime = Duration(minutes: 10);

class PlayerGamesController extends Notifier<PlayerGames> {
  PlayerGamesController(this._player);

  final GamesOfPlayer _player;

  /// When the site was last asked for the latest games.
  DateTime? get lookedAt => _lookedAt;
  DateTime? _lookedAt;

  @override
  PlayerGames build() {
    Future.microtask(refresh);
    return const PlayerGames(isLoading: true);
  }

  /// Loads the latest games. What was there before stays until then.
  Future<void> refresh() => _load(null);

  /// Loads the games before those that are there.
  Future<void> loadOlder() async {
    if (state.isLoading) return;
    if (state.next case final next?) await _load(next);
  }

  Future<void> _load(String? from) async {
    if (!ref.mounted) return;
    if (from == null) _lookedAt = ref.read(clockProvider)();
    final before = state;
    state = PlayerGames(
      games: before.games,
      next: before.next,
      isLoading: true,
      hasLoaded: before.hasLoaded,
      isAboutOlder: from != null,
    );
    try {
      final (:games, :next) = await ref.read(loadGamesProvider)(
        _player.site,
        _player.name,
        from: from,
      );
      if (!ref.mounted) return;
      state = PlayerGames(
        games: from == null ? games : [...before.games, ...games],
        next: next,
        hasLoaded: true,
      );
      if (from == null) {
        // As the player writes it, not as it was typed.
        final first = games.firstOrNull;
        final side = first?.sideOf(_player.name);
        final isNew = ref.read(playersProvider).find(_player.site, _player.name) == null;
        ref
            .read(playersProvider.notifier)
            .see(_player.site, side == null ? _player.name : first![side].name);
        if (isNew) ref.read(countProvider)(Event.sourceAdd(_player.site));
        // Not before, because there may be nobody of that name.
        if (ref.read(pendingClaimsProvider.notifier).take(_player)) {
          ref.read(claimPlayerProvider)(_player, isUser: true);
        }
        unawaited(ref.read(loadPlayerPictureProvider)(_player.site, _player.name));
      }
    } on OnlineException catch (error) {
      if (!ref.mounted) return;
      ref.read(countProvider)(Event.siteFail(_player.site, error.problem));
      state = PlayerGames(
        games: before.games,
        next: before.next,
        hasLoaded: before.hasLoaded,
        problem: error.problem,
        isAboutOlder: from != null,
      );
    }
  }
}

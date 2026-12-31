import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';

/// Remembers whether the user is a player, and which side is theirs in the games of that player.
final claimPlayerProvider = Provider<void Function(GamesOfPlayer player, {required bool isUser})>(
  (ref) => (player, {required isUser}) {
    final GamesOfPlayer(:site, :name) = player;
    ref.read(playersProvider.notifier).setIsUser(site, name, isUser: isUser);
    final library = ref.read(gameLibraryProvider.notifier);
    if (isUser) {
      library.setUser(name, linkStart: site.address);
      ref.read(countProvider)(Event.playerClaim(site));
    } else {
      library.clearUser(name, linkStart: site.address);
    }
  },
);

/// The players that the user has called their own before the site has said that there is somebody of that name.
final pendingClaimsProvider = NotifierProvider<PendingClaims, Set<GamesOfPlayer>>(
  PendingClaims.new,
);

class PendingClaims extends Notifier<Set<GamesOfPlayer>> {
  @override
  Set<GamesOfPlayer> build() => const {};

  void add(GamesOfPlayer player) => state = {...state, player};

  /// Returns whether [player] was among them.
  bool take(GamesOfPlayer player) {
    if (!state.contains(player)) return false;
    state = {...state}..remove(player);
    return true;
  }
}

/// Remembers whose games those of a new player are. The page about the player asks the site for them.
final addPlayerProvider = Provider<void Function(GamesOfPlayer player, {required bool isUser})>(
  (ref) => (player, {required isUser}) {
    // What was said about them last counts.
    ref.read(pendingClaimsProvider.notifier).take(player);
    final known = ref.read(playersProvider).find(player.site, player.name);
    if (known != null) {
      if (isUser && !known.isUser) ref.read(claimPlayerProvider)(player, isUser: true);
      return;
    }
    if (isUser) ref.read(pendingClaimsProvider.notifier).add(player);
    // The games may still be there of somebody who was removed. Only an answer of the site brings them back.
    if (ref.read(playerGamesProvider(player).exists)) {
      unawaited(ref.read(playerGamesProvider(player).notifier).refresh());
    }
  },
);

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/player_table.dart';

/// The players whose games the user has looked at. Kept only on this device.
final playersProvider = NotifierProvider<Players, List<PlayerRow>>(Players.new);

class Players extends Notifier<List<PlayerRow>> {
  PlayerTable get _table => PlayerTable(ref.read(databaseProvider));

  @override
  List<PlayerRow> build() {
    ref.watch(restoredProvider);
    return PlayerTable(ref.watch(databaseProvider)).readAll();
  }

  void see(GameSite site, String name) {
    _table.see(site.name, name, at: clock.now());
    state = _table.readAll();
  }

  void setIsUser(GameSite site, String name, {required bool isUser}) {
    _table.setIsUser(site.name, name, isUser: isUser);
    state = _table.readAll();
  }

  /// Returns how to bring the player back.
  void Function() delete(PlayerRow player) {
    final restore = _table.delete(player.site, player.name);
    state = _table.readAll();
    return () {
      restore();
      state = _table.readAll();
    };
  }
}

extension FindPlayer on List<PlayerRow> {
  PlayerRow? find(GameSite site, String name) =>
      where((it) => it.site == site.name && it.name.toLowerCase() == name.toLowerCase())
          .firstOrNull;
}

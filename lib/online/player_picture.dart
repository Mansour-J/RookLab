import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/player_table.dart';

/// The picture that was loaded last for a player, or null if there is none. Nothing is loaded for this.
final playerPictureProvider = Provider.autoDispose
    .family<Uint8List?, ({GameSite site, String name})>((ref, player) {
      ref.watch(restoredProvider);
      return PlayerTable(ref.watch(databaseProvider)).readPicture(player.site.name, player.name);
    });

typedef LoadPlayerPicture = Future<void> Function(GameSite site, String name);

/// Loads the picture of a player who is in [playersProvider], and keeps it. A game list is worth as much
/// without it, so no error comes of it: what was there before stays.
final loadPlayerPictureProvider = Provider<LoadPlayerPicture>((ref) {
  final getText = ref.watch(getTextProvider);
  final getBytes = ref.watch(getBytesProvider);
  final table = PlayerTable(ref.watch(databaseProvider));
  return (site, name) async {
    try {
      final address = switch (site) {
        GameSite.lichess => await _onLichess(getText, name),
        GameSite.chessCom => await _onChessCom(getText, name),
      };
      final picture = address == null ? null : await getBytes(address, accept: 'image/*');
      if (!ref.mounted || (picture != null && picture.length > _maxBytes)) return;
      table.setPicture(site.name, name, picture);
      ref.invalidate(playerPictureProvider);
    } on OnlineException {
      return;
    } on FormatException {
      return;
    }
  };
});

/// Both sites make them much smaller.
const _maxBytes = 1 << 20;

/// Players on Lichess have no picture of themselves, but can choose a small one to stand beside their
/// name.
Future<Uri?> _onLichess(GetText getText, String name) async =>
    switch (jsonDecode(await getText(Uri.https('lichess.org', '/api/user/$name')))) {
      {'flair': final String flair} when RegExp(r'^[\w.-]+$').hasMatch(flair) => Uri.https(
        'lichess1.org',
        '/assets/flair/img/$flair.webp',
      ),
      _ => null,
    };

Future<Uri?> _onChessCom(GetText getText, String name) async {
  final player = Uri.encodeComponent(name.toLowerCase());
  final answer = jsonDecode(await getText(Uri.parse('https://api.chess.com/pub/player/$player')));
  if (answer case {'avatar': final String avatar}) {
    final address = Uri.parse(avatar);
    // The address comes from the answer, and nothing else should ever be asked.
    if (address.scheme == 'https' && address.host == 'images.chesscomfiles.com') return address;
  }
  return null;
}

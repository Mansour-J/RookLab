import 'dart:isolate';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/maia/network.dart';

/// Chooses a move in the last of [positions], as a person with this [rating] would. The positions before
/// it are how the game got there.
typedef ChooseLikeAPerson = Future<Move> Function(List<Position> positions, {required int rating});

/// Maia, which stays in memory for as long as someone listens to this.
final maiaProvider = FutureProvider.autoDispose<ChooseLikeAPerson>(
  (ref) => ref.watch(maiaLoaderProvider)(),
  // Trying again is up to the user.
  retry: (_, _) => null,
);

/// How to get Maia ready. Tests replace it.
final maiaLoaderProvider = Provider<Future<ChooseLikeAPerson> Function()>((ref) => loadMaia);

/// Reads the network that comes with the app. Everything that takes time happens in the background.
Future<ChooseLikeAPerson> loadMaia() async {
  final data = await rootBundle.load('assets/maia/maia3-5m.bin');
  return _playerFrom(await _read(data));
}

// These are functions of their own, so that nothing else gets sent to the background with them.
Future<Maia> _read(ByteData data) => Isolate.run(() => Maia(MaiaNetwork.read(data)));

ChooseLikeAPerson _playerFrom(Maia maia) =>
    (positions, {required rating}) =>
        Isolate.run(() => pickMove(maia.chances(positions, rating: rating), math.Random()));

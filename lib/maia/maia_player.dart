import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dartchess/dartchess.dart' hide File;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/maia/maia.dart';
import 'package:rooklab/maia/network.dart';

/// Chooses a move in the last of [positions], as a person with this [rating] would. The positions before
/// it are how the game got there.
///
/// Others can choose from what Maia expects of people, too. They [choose] in the background, so they may not
/// hold on to anything that cannot be sent there.
typedef ChooseLikeAPerson = Future<Move> Function(
  List<Position> positions, {
  required int rating,
  ChooseFromChances choose,
});

/// Maia, which stays in memory for as long as someone listens to this. If it has to be downloaded first, the
/// user is asked, and this waits. Has a [MissingDownload] as its error if they do not want that.
final maiaProvider = FutureProvider.autoDispose<ChooseLikeAPerson>(
  (ref) async {
    if (!ref.watch(isReadyProvider(Download.maia))) {
      await ref.read(wantedDownloadsProvider.notifier).ask(Download.maia);
      // Now that it is there, this starts again.
      return Completer<ChooseLikeAPerson>().future;
    }
    return ref.read(maiaLoaderProvider)();
  },
  // Trying again is up to the user.
  retry: (_, _) => null,
);

/// How to get Maia ready. Tests replace it.
final maiaLoaderProvider = Provider<Future<ChooseLikeAPerson> Function()>(
  (ref) =>
      () => loadMaia((ref.read(downloadsProvider)[Download.maia]! as Downloaded).file),
);

/// Reads the network from [file]. Everything that takes time happens in the background.
Future<ChooseLikeAPerson> loadMaia(File file) async {
  final bytes = await file.readAsBytes();
  return _playerFrom(await _read(ByteData.sublistView(bytes)));
}

// These are functions of their own, so that nothing else gets sent to the background with them.
Future<Maia> _read(ByteData data) => Isolate.run(() => Maia(MaiaNetwork.read(data)));

ChooseLikeAPerson _playerFrom(Maia maia) =>
    (positions, {required rating, choose = chooseLikePeople}) =>
        Isolate.run(() => choose(maia.chances, positions, rating: rating, random: math.Random()));

import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:rooklab/app/app_destination.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/library/analyse_game.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/open_report.dart';

/// What leads from one feature to another. The features do not know each other.
final connections = <Override>[
  openOnBoardProvider.overrideWith(
    (ref) => (game, orientation) {
      ref.read(boardControllerProvider.notifier).load(game, orientation: orientation);
      ref.read(routerProvider).go(boardLocation);
    },
  ),
  playFromProvider.overrideWith(
    (ref) => (position, side) {
      ref.read(playStartProvider.notifier).select(position, side);
      // That is what these links promise, whatever the user played the last time.
      unawaited(ref.read(pairingProvider.notifier).select(Pairing.computer));
      ref.read(routerProvider).go(AppDestination.play.path);
    },
  ),
  openReportProvider.overrideWith(
    (ref) =>
        (id, {required ply}) =>
            ref.read(routerProvider).go('${ref.read(gameLocationProvider)(id)}?ply=$ply'),
  ),
  analyseGameProvider.overrideWith(
    (ref) => (game) {
      final [(:id, isNew: _)] = ref.read(gameLibraryProvider.notifier).add([game]);
      if (!ref.read(gameLibraryProvider.notifier).row(id)!.isAnalysed) {
        ref.read(gameAnalyserProvider.notifier).analyse([id]);
      }
      ref.read(routerProvider).go(ref.read(gameLocationProvider)(id));
    },
  ),
];

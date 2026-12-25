import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:rooklab/app/app_destination.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/features/board/board_command.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';

/// What leads from one feature to another. The features do not know each other.
final connections = <Override>[
  openOnBoardProvider.overrideWith(
    (ref) => (game, orientation) {
      ref.read(boardControllerProvider.notifier).load(game, orientation: orientation);
      ref.read(routerProvider).go(AppDestination.board.path);
    },
  ),
  analyseGameProvider.overrideWith(
    (ref) => (game) {
      final [(:id, isNew: _)] = ref.read(gameLibraryProvider.notifier).add([game]);
      if (!ref.read(gameLibraryProvider.notifier).row(id)!.isAnalysed) {
        ref.read(gameAnalyserProvider.notifier).analyse([id]);
      }
      ref.read(routerProvider).go(gameLocation(id));
    },
  ),
];

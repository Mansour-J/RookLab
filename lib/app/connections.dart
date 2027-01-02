import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app_destination.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/chessboard/play_from.dart';
import 'package:rooklab/downloads/download_prompt.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/exercises/report_page.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/position_games.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/openings/openings_screen.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/scan/arrived_picture.dart';
import 'package:rooklab/features/scan/check_screen.dart';
import 'package:rooklab/features/sheet/sheet_screen.dart';
import 'package:rooklab/features/studies/keep_dialog.dart';
import 'package:rooklab/features/studies/study_words.dart';
import 'package:rooklab/library/analyse_game.dart';
import 'package:rooklab/library/find_games.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/library/open_report.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/pictures/scan_page.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/open_picture.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/log_line.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';
import 'package:rooklab/studies/keep_studies.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/training/open_opening.dart';

/// How the app and the board look.
const _look = {
  PreferenceKey.themeMode,
  PreferenceKey.appColors,
  PreferenceKey.boardColors,
  PreferenceKey.boardBorder,
  PreferenceKey.pieceDesign,
  PreferenceKey.coordinates,
  PreferenceKey.moveSpeed,
};

/// What leads from one feature to another, and to the statistics. They do not know each other.
final connections = <Override>[
  openOnBoardProvider.overrideWith(
    (ref) => (game, orientation) {
      ref.read(boardControllerProvider.notifier).load(game, orientation: orientation);
      ref.read(routerProvider).go(boardLocation);
    },
  ),
  putOnBoardProvider.overrideWith(
    (ref) =>
        (game, orientation) =>
            ref.read(boardControllerProvider.notifier).load(game, orientation: orientation),
  ),
  gameOnBoardProvider.overrideWith((ref) => ref.watch(boardControllerProvider).game),
  openStudyProvider.overrideWith(
    (ref) => (id) {
      final studies = ref.read(studiesProvider.notifier);
      final study = studies.find(id);
      if (study == null) return;
      // It may be there already, at the move where the user has left it.
      if (ref.read(boardControllerProvider).study != id) {
        ref
            .read(boardControllerProvider.notifier)
            .load(study.game, orientation: study.side, study: id);
      }
      studies.change(id, (study) => study.copyWith(openedAt: clock.now()));
      ref.read(routerProvider).go(boardLocation);
    },
  ),
  openStudyPageProvider.overrideWith(
    (ref) =>
        (id) => ref.read(routerProvider).go(studyLocation(id)),
  ),
  trainStudyProvider.overrideWith(
    (ref) =>
        (id) => ref.read(routerProvider).go(trainLocation(studies: [id])),
  ),
  askToKeepProvider.overrideWith(
    (ref) => (studies) async {
      final context = ref.read(routerProvider).routerDelegate.navigatorKey.currentContext;
      if (context == null || studies.isEmpty) return const [];
      return showKeepDialog(context, studies);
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
  openOpeningProvider.overrideWith(
    (ref) => (opening, side) {
      ref.read(explorerProvider.notifier).open(opening.game, orientation: side);
      ref.read(routerProvider).go('/training/openings');
    },
  ),
  openReportProvider.overrideWith(
    (ref) =>
        (id, {required ply}) =>
            ref.read(routerProvider).go('${ref.read(gameLocationProvider)(id)}?ply=$ply'),
  ),
  reportPageProvider.overrideWithValue(
    (id, {required ply}) => ReportScreen(id, ply: ply, isOnTop: true),
  ),
  findGamesProvider.overrideWith(
    (ref) => (position, {group, where}) {
      final context = ref.read(routerProvider).routerDelegate.navigatorKey.currentContext;
      if (context == null) return;
      unawaited(showPositionGames(context, position, group: group, where: where));
    },
  ),
  openSheetProvider.overrideWith(
    (ref) => (entries, {title}) {
      ref.read(countProvider)(Event.areaUse(Area.sheets));
      final navigator = ref.read(routerProvider).routerDelegate.navigatorKey.currentState;
      unawaited(
        navigator?.push(
          MaterialPageRoute<void>(builder: (_) => SheetScreen(entries, title: title)),
        ),
      );
    },
  ),
  openPictureProvider.overrideWith(
    (ref) => (file) {
      ref.read(arrivedPictureProvider.notifier).put(file);
      ref.read(routerProvider).go(scanLocation);
    },
  ),
  correctBoardProvider.overrideWith(
    (ref) =>
        (picture, found) async => ref
            .read(routerProvider)
            .routerDelegate
            .navigatorKey
            .currentState
            ?.push(
              MaterialPageRoute<CorrectedBoard>(
                builder: (_) => CheckScreen(picture: picture, found: found),
              ),
            ),
  ),
  onDownloadRefusedProvider.overrideWith(
    (ref) =>
        (download) =>
            ref.read(countProvider)(Event.downloadFinish(download, DownloadOutcome.refused)),
  ),
  onEngineFailureProvider.overrideWith(
    (ref) =>
        (reason) => ref.read(errorLogProvider).add(reason, null, during: 'the engine'),
  ),
  onAnswerProvider.overrideWith(
    (ref) =>
        (address, status, time) =>
            ref.read(noteProvider)(LogLine.site(address, status: status, time: time)),
  ),
  onSettingChosenProvider.overrideWith(
    (ref) => (key) {
      if (_look.contains(key)) ref.read(countProvider)(Event.areaUse(Area.look));
    },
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

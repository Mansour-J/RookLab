import 'package:clock/clock.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:rooklab/app/app.dart';
import 'package:rooklab/app/connections.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/app/save_on_exit.dart';
import 'package:rooklab/app/usage_observer.dart';
import 'package:rooklab/app/usage_watcher.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/board/saved_board.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/library/position_index.dart';
import 'package:rooklab/maia/maia_player.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';
import 'package:rooklab/signals/sound_player.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/storage/saved_text.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:sqlite3/sqlite3.dart';

/// The app, with everything loaded that its first frame needs. Otherwise it would start in the wrong
/// colours, without pieces, and with another game.
///
/// The [errors] hear of whatever goes wrong, and of what has gone wrong already.
///
/// Tests pass their own [openText], [openGames], [connectToEngine], [getMaia], [openDownloads],
/// [builtIn], [getText], [getBytes], [sendForm], [sendJson], [soundPlayer], [findFacts], [updateInstaller]
/// and [overrides], because files, other programs, the internet, the loudspeaker and calculating in the
/// background take real time, which stands still in a test.
Future<Widget> loadApp({
  ErrorLog? errors,
  Future<SavedText> Function(String name) openText = SavedText.open,
  Future<Database> Function() openGames = openDatabase,
  Future<EngineConnection> Function()? connectToEngine,
  Future<ChooseLikeAPerson> Function()? getMaia,
  Future<DownloadStore> Function() openDownloads = DownloadStore.open,
  Set<Download>? builtIn,
  GetText? getText,
  GetBytes? getBytes,
  SendForm? sendForm,
  SendJson? sendJson,
  SoundPlayer? soundPlayer,
  FactsFinder? findFacts,
  UpdateInstaller? updateInstaller,
  List<Override> overrides = const [],
}) async {
  final startedAt = clock.now();
  storageErrors.value = 0;
  final installer = updateInstaller ?? await _openInstaller();
  await _tryUpdateStep(installer.start);
  final (preferences, board, play, statistics, database, downloads) = await (
    openPreferences(),
    openText('board.json'),
    openText('play.json'),
    // The rules for backups in `android/app/src/main/res/xml` leave this one out.
    openText('statistics.json'),
    _open(openGames),
    openDownloads(),
  ).wait;
  final log = errors ?? ErrorLog();
  final container = ProviderContainer(
    observers: [UsageObserver(log)],
    overrides: [
      startedAtProvider.overrideWithValue(startedAt),
      errorLogProvider.overrideWithValue(log),
      preferencesProvider.overrideWithValue(preferences),
      savedBoardProvider.overrideWithValue(board),
      savedPlayProvider.overrideWithValue(play),
      savedStatisticsProvider.overrideWithValue(statistics),
      countedVersionProvider.overrideWithValue(appVersion),
      databaseProvider.overrideWithValue(database ?? openTemporaryDatabase()),
      isDatabaseTemporaryProvider.overrideWithValue(database == null),
      downloadStoreProvider.overrideWithValue(downloads),
      builtInProvider.overrideWithValue(builtIn ?? {if (hasStockfish) Download.stockfish}),
      if (connectToEngine != null) engineConnectorProvider.overrideWithValue(connectToEngine),
      if (getMaia != null) maiaLoaderProvider.overrideWithValue(getMaia),
      if (getText != null) getTextProvider.overrideWithValue(getText),
      if (getBytes != null) getBytesProvider.overrideWithValue(getBytes),
      if (sendForm != null) sendFormProvider.overrideWithValue(sendForm),
      if (sendJson != null) sendJsonProvider.overrideWithValue(sendJson),
      if (soundPlayer != null) soundPlayerProvider.overrideWithValue(soundPlayer),
      if (findFacts != null) factsFinderProvider.overrideWithValue(findFacts),
      updateInstallerProvider.overrideWithValue(installer),
      ...connections,
      ...overrides,
    ],
  );
  await container.read(pieceDesignProvider).load();
  // Goes on in the background, whatever is on the screen.
  container
    ..listen(puzzleFinderProvider, (_, _) {})
    ..listen(positionIndexProvider, (_, _) {});
  await _tryUpdateStep(installer.confirm);
  return UncontrolledProviderScope(
    container: container,
    child: const SaveOnExit(child: RookLabApp()),
  );
}

Future<UpdateInstaller> _openInstaller() async {
  try {
    return await UpdateInstaller.forThisDevice();
  } on Exception {
    return const NoInstaller();
  }
}

/// Whatever is wrong with an update, the app can be used without it.
Future<void> _tryUpdateStep(Future<void> Function() step) async {
  try {
    await step();
  } on Exception catch (error, stackTrace) {
    FlutterError.reportError(
      FlutterErrorDetails(
        exception: error,
        stack: stackTrace,
        library: ErrorLog.ourLibrary,
        context: ErrorDescription('while putting a new version in place'),
      ),
    );
  }
}

/// Null if the database cannot be opened, for example because it is from a newer version of the app. The
/// board works without it, so that is no reason not to start.
Future<Database?> _open(Future<Database> Function() openGames) async {
  try {
    return await openGames();
  } on Object catch (error, stackTrace) {
    reportStorageError(error, stackTrace, 'while opening the games');
    return null;
  }
}

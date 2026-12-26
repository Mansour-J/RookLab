import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:rooklab/app/app.dart';
import 'package:rooklab/app/connections.dart';
import 'package:rooklab/app/save_on_exit.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/board/saved_board.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/maia/maia_player.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/own_puzzles/puzzle_finder.dart';
import 'package:rooklab/signals/sound_player.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/storage/saved_text.dart';
import 'package:sqlite3/sqlite3.dart';

/// The app, with everything loaded that its first frame needs. Otherwise it would start in the wrong
/// colours, without pieces, and with another game.
///
/// Tests pass their own [openText], [openGames], [connectToEngine], [getMaia], [openDownloads],
/// [builtIn], [getText], [getBytes], [soundPlayer], [findFacts] and [overrides], because files, other
/// programs, the internet, the loudspeaker and calculating in the background take real time, which stands still in a test.
Future<Widget> loadApp({
  Future<SavedText> Function(String name) openText = SavedText.open,
  Future<Database> Function() openGames = openDatabase,
  Future<EngineConnection> Function()? connectToEngine,
  Future<ChooseLikeAPerson> Function()? getMaia,
  Future<DownloadStore> Function() openDownloads = DownloadStore.open,
  Set<Download>? builtIn,
  GetText? getText,
  GetBytes? getBytes,
  SoundPlayer? soundPlayer,
  FactsFinder? findFacts,
  List<Override> overrides = const [],
}) async {
  final (preferences, board, play, database, downloads) = await (
    openPreferences(),
    openText('board.json'),
    openText('play.json'),
    _open(openGames),
    openDownloads(),
  ).wait;
  final container = ProviderContainer(
    overrides: [
      preferencesProvider.overrideWithValue(preferences),
      savedBoardProvider.overrideWithValue(board),
      savedPlayProvider.overrideWithValue(play),
      databaseProvider.overrideWithValue(database ?? openTemporaryDatabase()),
      isDatabaseTemporaryProvider.overrideWithValue(database == null),
      downloadStoreProvider.overrideWithValue(downloads),
      builtInProvider.overrideWithValue(builtIn ?? {if (hasStockfish) Download.stockfish}),
      if (connectToEngine != null) engineConnectorProvider.overrideWithValue(connectToEngine),
      if (getMaia != null) maiaLoaderProvider.overrideWithValue(getMaia),
      if (getText != null) getTextProvider.overrideWithValue(getText),
      if (getBytes != null) getBytesProvider.overrideWithValue(getBytes),
      if (soundPlayer != null) soundPlayerProvider.overrideWithValue(soundPlayer),
      if (findFacts != null) factsFinderProvider.overrideWithValue(findFacts),
      ...connections,
      ...overrides,
    ],
  );
  await container.read(pieceDesignProvider).load();
  // Goes on in the background, whatever is on the screen.
  container.listen(puzzleFinderProvider, (_, _) {});
  return UncontrolledProviderScope(
    container: container,
    child: const SaveOnExit(child: RookLabApp()),
  );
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

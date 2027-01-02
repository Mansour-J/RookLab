import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Everything RookLab keeps in the platform's preferences store.
enum PreferenceKey {
  themeMode('appearance.themeMode'),
  appColors('appearance.colors'),
  boardColors('board.colors'),
  boardBorder('board.border'),
  pieceDesign('board.pieces'),
  coordinates('board.coordinates'),
  moveSpeed('board.moveSpeed'),
  markKinds('marks.kinds'),
  markPlaces('marks.places'),
  repertoireLimit('training.repertoireLimit'),
  soundIsOn('signals.sound'),
  soundSet('signals.soundSet'),
  vibrationIsOn('signals.vibration'),
  engineIsOn('engine.isOn'),
  engineDepth('engine.depth'),
  engineLines('engine.lines'),
  enginePower('engine.power'),
  bestMoveArrow('engine.bestMoveArrow'),
  threatIsShown('engine.threat'),

  /// Up to version 1.9.0. Now there are the next three in its place, and it only says what they begin with.
  gameDepth('engine.gameDepth'),
  reportKind('engine.reportKind'),
  quickLimit('engine.quickLimit'),
  deepLimit('engine.deepLimit'),
  savesPower('engine.savesPower'),
  engineNodes('engine.nodes'),
  thinksWhileHidden('engine.thinksWhileHidden'),
  engineThreads('engine.threads', isOnlyHere: true),
  engineMemory('engine.memory', isOnlyHere: true),
  tablebaseFolder('engine.tablebases', isOnlyHere: true),
  ownEngine('engine.own', isOnlyHere: true),

  playOpponent('play.opponent'),
  playRating('play.rating'),
  playLevel('play.level'),
  playBot('play.bot'),
  playBotRating('play.botRating'),
  playBotLevel('play.botLevel'),
  playStart('play.start'),
  playSide('play.side'),
  playPairing('play.pairing'),
  playWhiteName('play.whiteName'),
  playBlackName('play.blackName'),
  playTurning('play.turning'),
  playSpeed('play.speed'),
  playMatchBar('play.matchBar'),
  playWhiteOpponent('play.white.opponent'),
  playWhiteRating('play.white.rating'),
  playWhiteLevel('play.white.level'),
  playWhiteBot('play.white.bot'),
  playWhiteBotRating('play.white.botRating'),
  playWhiteBotLevel('play.white.botLevel'),
  playBlackOpponent('play.black.opponent'),
  playBlackRating('play.black.rating'),
  playBlackLevel('play.black.level'),
  playBlackBot('play.black.bot'),
  playBlackBotRating('play.black.botRating'),
  playBlackBotLevel('play.black.botLevel'),
  playTime('play.time'),
  playPremoves('play.premoves'),
  playResigns('play.resigns'),
  playDrawOffers('play.drawOffers'),
  playAsksToPlayOn('play.asksToPlayOn'),
  playFeedback('play.feedback'),
  playPauseAtBlunders('play.pauseAtBlunders'),
  playPauseAtMistakes('play.pauseAtMistakes'),
  playExplainMoves('play.explainMoves'),
  playJudgeOpponent('play.judgeOpponent'),
  playEvaluationBar('play.evaluationBar'),
  playEvaluationNumber('play.evaluationNumber'),
  playWithoutHelp('play.withoutHelp'),
  puzzleCollection('training.puzzleCollection'),
  findsPuzzles('training.findsPuzzles'),
  bookTextSize('books.textSize'),
  bookPace('books.pace'),
  bookPlaysVariations('books.playsVariations'),
  bookGuesses('books.guesses'),
  bookTurningExplained('books.turningExplained'),
  darkPages('books.darkPages'),
  findsDiagrams('books.findsDiagrams'),
  documentZoom('books.zoom', isOnlyHere: true),
  documentBoardSize('books.boardSize', isOnlyHere: true),
  nextPuzzleByItself('training.nextPuzzleByItself'),
  woodpeckerByItself('training.woodpeckerByItself'),
  woodpeckerClock('training.woodpeckerClock'),
  spacedByItself('training.spacedByItself'),
  spacedClock('training.spacedClock'),
  sheetPaper('sheets.paper'),
  sheetOptions('sheets.options'),
  countsUse('statistics.countsUse');

  const PreferenceKey(this.storageKey, {this.isOnlyHere = false});

  /// The name the value is stored under. Changing one loses the setting for everybody who has it.
  final String storageKey;

  /// Whether the value is about this device, and makes no sense on another. It is not in a backup then, and
  /// not taken from one.
  final bool isOnlyHere;
}

/// The opened preferences store. Reads are synchronous.
///
/// Overridden in `loadApp`, because the store has to be opened before the first frame: the theme
/// depends on it.
final preferencesProvider = Provider<SharedPreferencesWithCache>(
  (ref) => throw StateError('preferencesProvider has no value until loadApp() overrides it.'),
);

/// Opens the preferences store.
///
/// On Windows and Linux the store is a JSON file that is rewritten in place, so a crash or a power
/// cut can leave it unreadable, and it would then fail to open on every launch. Losing settings is
/// better than an app that no longer starts: the file is set aside and the settings start over.
Future<SharedPreferencesWithCache> openPreferences() async {
  try {
    return await _open();
  } on Exception catch (error, stackTrace) {
    reportStorageError(error, stackTrace, 'while opening the preferences, which are now reset');
    await _setAsideStore();
    return _open();
  }
}

Future<SharedPreferencesWithCache> _open() => SharedPreferencesWithCache.create(
  cacheOptions: SharedPreferencesWithCacheOptions(
    allowList: {for (final key in PreferenceKey.values) key.storageKey},
  ),
);

Future<void> _setAsideStore() async {
  if (!Platform.isWindows && !Platform.isLinux) return;
  final directory = await getApplicationSupportDirectory();
  final store = File('${directory.path}${Platform.pathSeparator}shared_preferences.json');
  if (store.existsSync()) store.renameSync('${store.path}.unreadable');
}

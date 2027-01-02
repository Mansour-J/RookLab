import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';

import '../support/app.dart';
import '../support/files.dart';

/// Fails to open for as long as the damaged [file] is there, as on Windows and Linux.
base class _StoreInDamagedFile extends InMemorySharedPreferencesAsync {
  _StoreInDamagedFile(this.file) : super.empty();

  final File file;

  @override
  Future<Map<String, Object>> getPreferences(
    GetPreferencesParameters parameters,
    SharedPreferencesOptions options,
  ) {
    if (file.existsSync()) throw const FormatException('Unexpected end of input');
    return super.getPreferences(parameters, options);
  }
}

void main() {
  tearDown(() => SharedPreferencesAsyncPlatform.instance = null);

  test('values are still there when the store is opened again', () async {
    storePreferences({});
    for (final key in PreferenceKey.values) {
      await (await openPreferences()).setString(key.storageKey, 'value of ${key.name}');
    }
    final reopened = await openPreferences();
    for (final key in PreferenceKey.values) {
      expect(reopened.getString(key.storageKey), 'value of ${key.name}');
    }
  });

  test('the names that values are stored under have not changed', () {
    // Renaming one would silently reset the setting for everybody who has it.
    expect(
      {for (final key in PreferenceKey.values) key.name: key.storageKey},
      {
        'themeMode': 'appearance.themeMode',
        'appColors': 'appearance.colors',
        'boardColors': 'board.colors',
        'boardBorder': 'board.border',
        'pieceDesign': 'board.pieces',
        'coordinates': 'board.coordinates',
        'moveSpeed': 'board.moveSpeed',
        'markKinds': 'marks.kinds',
        'markPlaces': 'marks.places',
        'repertoireLimit': 'training.repertoireLimit',
        'soundIsOn': 'signals.sound',
        'soundSet': 'signals.soundSet',
        'vibrationIsOn': 'signals.vibration',
        'engineIsOn': 'engine.isOn',
        'engineDepth': 'engine.depth',
        'engineLines': 'engine.lines',
        'enginePower': 'engine.power',
        'bestMoveArrow': 'engine.bestMoveArrow',
        'threatIsShown': 'engine.threat',
        'gameDepth': 'engine.gameDepth',
        'reportKind': 'engine.reportKind',
        'quickLimit': 'engine.quickLimit',
        'deepLimit': 'engine.deepLimit',
        'savesPower': 'engine.savesPower',
        'engineNodes': 'engine.nodes',
        'thinksWhileHidden': 'engine.thinksWhileHidden',
        'engineThreads': 'engine.threads',
        'engineMemory': 'engine.memory',
        'tablebaseFolder': 'engine.tablebases',
        'ownEngine': 'engine.own',
        'playOpponent': 'play.opponent',
        'playRating': 'play.rating',
        'playLevel': 'play.level',
        'playBot': 'play.bot',
        'playBotRating': 'play.botRating',
        'playBotLevel': 'play.botLevel',
        'playStart': 'play.start',
        'playSide': 'play.side',
        'playPairing': 'play.pairing',
        'playWhiteName': 'play.whiteName',
        'playBlackName': 'play.blackName',
        'playTurning': 'play.turning',
        'playSpeed': 'play.speed',
        'playMatchBar': 'play.matchBar',
        'playWhiteOpponent': 'play.white.opponent',
        'playWhiteRating': 'play.white.rating',
        'playWhiteLevel': 'play.white.level',
        'playWhiteBot': 'play.white.bot',
        'playWhiteBotRating': 'play.white.botRating',
        'playWhiteBotLevel': 'play.white.botLevel',
        'playBlackOpponent': 'play.black.opponent',
        'playBlackRating': 'play.black.rating',
        'playBlackLevel': 'play.black.level',
        'playBlackBot': 'play.black.bot',
        'playBlackBotRating': 'play.black.botRating',
        'playBlackBotLevel': 'play.black.botLevel',
        'playTime': 'play.time',
        'playPremoves': 'play.premoves',
        'playResigns': 'play.resigns',
        'playDrawOffers': 'play.drawOffers',
        'playAsksToPlayOn': 'play.asksToPlayOn',
        'playFeedback': 'play.feedback',
        'playPauseAtBlunders': 'play.pauseAtBlunders',
        'playPauseAtMistakes': 'play.pauseAtMistakes',
        'playExplainMoves': 'play.explainMoves',
        'playJudgeOpponent': 'play.judgeOpponent',
        'playEvaluationBar': 'play.evaluationBar',
        'playEvaluationNumber': 'play.evaluationNumber',
        'playWithoutHelp': 'play.withoutHelp',
        'puzzleCollection': 'training.puzzleCollection',
        'findsPuzzles': 'training.findsPuzzles',
        'sheetPaper': 'sheets.paper',
        'sheetOptions': 'sheets.options',
        'bookTextSize': 'books.textSize',
        'bookPace': 'books.pace',
        'bookPlaysVariations': 'books.playsVariations',
        'bookGuesses': 'books.guesses',
        'bookTurningExplained': 'books.turningExplained',
        'darkPages': 'books.darkPages',
        'findsDiagrams': 'books.findsDiagrams',
        'documentZoom': 'books.zoom',
        'documentBoardSize': 'books.boardSize',
        'nextPuzzleByItself': 'training.nextPuzzleByItself',
        'woodpeckerByItself': 'training.woodpeckerByItself',
        'woodpeckerClock': 'training.woodpeckerClock',
        'spacedByItself': 'training.spacedByItself',
        'spacedClock': 'training.spacedClock',
        'countsUse': 'statistics.countsUse',
      },
    );
  });

  test(
    'a damaged file is reported and set aside, and the settings start over',
    () async {
      final directory = useTemporaryFolder();
      const damage = '{"appearance.themeMode": "da';
      final file = File('${directory.path}/shared_preferences.json')..writeAsStringSync(damage);
      SharedPreferencesAsyncPlatform.instance = _StoreInDamagedFile(file);

      final reported = collectReportedErrors();

      final preferences = await openPreferences();
      expect(preferences.keys, isEmpty);
      expect(reported.single, isFormatException);
      expect(File('${file.path}.unreadable').readAsStringSync(), damage);
    },
    // Elsewhere the preferences are not kept in a file of our own.
    skip: !Platform.isWindows && !Platform.isLinux,
  );
}

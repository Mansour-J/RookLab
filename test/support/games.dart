import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/library/game_analysis.dart';
import 'package:rooklab/library/game_library.dart';

import 'app.dart';

/// Morphy's opera game.
const operaGame = '''
[Event "A night at the opera"]
[Date "1858.??.??"]
[White "Paul Morphy"]
[Black "Duke Karl / Count Isouard"]
[Result "1-0"]

1. e4 e5 2. Nf3 d6 3. d4 Bg4 4. dxe5 Bxf3 5. Qxf3 dxe5 6. Bc4 Nf6 7. Qb3 Qe7 8. Nc3 c6 9. Bg5 b5
10. Nxb5 cxb5 11. Bxb5+ Nbd7 12. O-O-O Rd8 13. Rxd7 Rxd7 14. Rd1 Qe6 15. Bxd7+ Nxd7 16. Qb8+ Nxb8
17. Rd8# 1-0
''';

/// What Stockfish 19 says about it.
const operaAnalysis = '''
{"version": 1, "depth": 18, "positions": [
  "33 e2e4 e7e5 g1f3 b8c6 f1b5 g8f6 e1h1 f6e4",
  "29 e7e5 g1f3 b8c6 f1b5 g8f6 e1h1 f6e4 f1e1",
  "25 g1f3 b8c6 f1b5 g8f6 e1h1 f6e4 f1e1 e4d6",
  "36 b8c6 f1b5 g8f6 e1h1 f6e4 f1e1 e4d6 f3e5",
  "66 d2d4 e5d4 f3d4 g8f6 b1c3 b8c6 c1f4 f8e7",
  "67 g8f6 d4e5 f6e4 d1d5 e4c5 c1g5 c8e6 d5c5",
  "123 d4e5 b8c6 e5d6 f8d6 b1c3 d8d7 h2h3 g4h5",
  "122 b8c6 e5d6 f8d6 h2h3 g4h5 b1c3 d8d7 c1e3",
  "222 d1f3 d6e5 f3b3 b8d7 c1e3 f8c5 e3c5 d7c5",
  "213 d6e5 f3b3 b8d7 c1e3 f8c5 e3c5 d7c5 b3b5",
  "194 f3b3 b8d7 c1e3 f8c5 e3c5 d7c5 b3b5 c5d7",
  "152 d8f6 f3b3 b8d7 b3b7 a8b8 b7a6 f6a6 c4a6",
  "313 f3b3 d8e7 b1c3 c7c6 c1g5 e8d8 e1a1 d8c7",
  "316 d8e7 b1c3 c7c6 c1g5 e8d8 e1a1 d8c7 c4f7",
  "310 b1c3 c7c6 c1g5 e8d8 e1a1 d8c7 c4f7 b8d7",
  "299 c7c6 c1g5 e8d8 a2a4 d8c7 c4f7 b8d7 e1a1",
  "294 c1g5 e8d8 e1a1 d8c7 c4f7 b8d7 a2a4 a7a5",
  "290 e8d8 c4f7 d8c7 e1a1 b8d7 a2a4 a7a5 f2f3",
  "578 c3b5 e7b4 b3b4 f8b4 c2c3 c6b5 c4b5 e8e7",
  "563 e7b4 b3b4 f8b4 c2c3 c6b5 c4b5 e8e7 c3b4",
  "807 c4b5 e8d8 e1a1 d8c8 d1d3 e7b4 d3c3 c8b7",
  "836 e8d8 e1a1 d8c8 d1d3 e7b4 d3c3 c8b7 b3f7",
  "842 e1a1 e7c5 g5f6 g7f6 b5d7 e8e7 d7g4 f6f5",
  "820 e7c5 d1d7 f6d7 b5d7 e8d7 b3b7 d7e6 b7a8",
  "853 d1d7 f6d7 g5e7 f8e7 h1d1 e8h8 b5d7 e7c5",
  "845 f6d7 g5e7 f8e7 h1d1 e8h8 d1d7 d8d7 b5d7",
  "856 h1d1 e7b4 g5f6 f8c5 b5d7 e8f8 b3b4 c5b4",
  "860 e7d6 b5d7 f6d7 d1d6 f8d6 b3b7 e8h8 b7d7",
  "1162 b5d7 e6d7 b3b8 e8e7 b8e5 e7d8 g5f6 g7f6",
  "1166 e6d7 b3b8 e8e7 b8e5 e7d8 g5f6 g7f6 e5f6",
  "w2 b3b8 d7b8 d1d8",
  "w1 d7b8 d1d8",
  "w1 d1d8",
  "w0"
]}
''';

/// The rows of the games of [player], in any list of games.
Finder gamesOf(String player) => find.byWidgetPredicate(
  (it) => it is GameCard && (it.white.name == player || it.black.name == player),
);

extension LibraryTester on WidgetTester {
  /// Opens a part of the report, if there is room for it.
  Future<void> chooseTab(String label) async {
    final tab = find.widgetWithText(Tab, label).hitTestable();
    if (tab.evaluate().isNotEmpty) await tapAndSettle(tab);
  }

  /// Chooses [choice] with the filter of a player, such as “Blitz”, or takes it back.
  Future<void> filterBy(String choice) async {
    await tapAndSettle(
      find
          .byWidgetPredicate((it) => it is Text && (it.data ?? '').startsWith('Filter'))
          .hitTestable(),
    );
    final chip = find.widgetWithText(ChoiceChip, choice);
    await ensureVisible(chip);
    await pumpAndSettle();
    await tapAndSettle(chip);
    await tapAndSettle(find.text('Close'));
  }

  /// Begins to choose single games of a player.
  Future<void> chooseGames() async {
    await tapAndSettle(find.byTooltip('More').hitTestable());
    await tapAndSettle(find.text('Choose games'));
  }

  /// Says that the player whose page is open is the user, or takes it back.
  Future<void> pressThisIsMe() async {
    await tapAndSettle(find.byTooltip('More').hitTestable());
    await tapAndSettle(find.widgetWithText(CheckboxMenuButton, 'This is me'));
  }

  GameLibrary get library => container().read(gameLibraryProvider.notifier);

  /// Has the opera game [count] times in the library, each on another day, as if the user had played
  /// it as [side]. With another [result] than that of the game, it ended just before the mate.
  void addManyGames(int count, {Side side = Side.black, String result = '1-0'}) {
    final isWhole = result == '1-0';
    final pgn = isWhole
        ? operaGame
        : operaGame.replaceFirst('17. Rd8# 1-0', result).replaceFirst('"1-0"', '"$result"');
    final analysis = GameAnalysis.read(
      isWhole ? operaAnalysis : operaAnalysis.replaceFirst(',\n  "w0"', ''),
    );
    for (var day = 1; day <= count; day++) {
      final date = '2025.${day.isEven ? '11' : '12'}.${'$day'.padLeft(2, '0')}';
      final game = readGame(
        pgn
            .replaceFirst('1858.??.??', date)
            // The same game twice would count as one.
            .replaceFirst('A night at the opera', 'Game as ${side.name}')
            .replaceFirst('[Result', '[TimeControl "180"]\n[Result'),
      ).game;
      final [(:id, isNew: _)] = library.add([game]);
      library
        ..setSide(id, side)
        ..setAnalysis(id, game, analysis);
    }
  }

  /// Answers for every position that the analysis asks about.
  Future<void> analyseEverything() async {
    for (var i = 0; i < 200 && engine.isSearching; i++) {
      engine
        ..report(16, ['cp 20 pv e2e4'])
        ..finish();
      await pump();
      await pump();
    }
    await pumpAndSettle();
  }

  /// Puts Morphy's opera game into the library, with its analysis. Returns its identifier.
  String addOperaGame() {
    final game = readGame(operaGame).game;
    final [(:id, isNew: _)] = library.add([game]);
    library.setAnalysis(id, game, GameAnalysis.read(operaAnalysis));
    return id;
  }
}

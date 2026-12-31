// The page about the games of the user: how it finds out who they are, what it shows then, and when it asks the sites.
import 'dart:async';
import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/exercises/exercise_layout.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/features/games/last_game_card.dart';
import 'package:rooklab/features/games/own_accounts.dart';
import 'package:rooklab/features/games/own_games_screen.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/player_screen.dart';
import 'package:rooklab/features/games/report_screen.dart';
import 'package:rooklab/features/insights/main_finding.dart';
import 'package:rooklab/features/insights/topic_screen.dart';
import 'package:rooklab/features/training/mistakes_card.dart';
import 'package:rooklab/features/training/own_puzzles_screen.dart';
import 'package:rooklab/features/training/today_screen.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/training/training.dart';

import '../support/app.dart';
import '../support/every_screen.dart' show platformOf;
import '../support/games.dart';
import '../support/own_puzzles.dart';
import '../support/web.dart';

/// The time on the device. It only passes when a test says so.
late DateTime _now;

const _page = '/training/games';

final _scrollable = find.byType(Scrollable);

extension on WidgetTester {
  Future<void> start({Size screen = Screens.phone}) => startApp(
    screen: screen,
    onBoard: false,
    overrides: [clockProvider.overrideWithValue(() => _now)],
  );

  Players get players => container().read(playersProvider.notifier);

  void beOnLichess(String name) => players
    ..see(GameSite.lichess, name)
    ..setIsUser(GameSite.lichess, name, isUser: true);

  bool isUser(String name, {GameSite site = GameSite.lichess}) =>
      container().read(playersProvider).find(site, name)?.isUser ?? false;

  /// So many that they say what to work on.
  void addTellingGames() => this
    ..addManyGames(9)
    ..addManyGames(12, side: Side.white)
    ..addManyGames(6, side: Side.white, result: '1/2-1/2');

  Future<void> scrollTo(Finder finder) async {
    if (finder.evaluate().isEmpty) {
      final page = find.descendant(of: find.byType(OwnGamesScreen), matching: _scrollable);
      await scrollUntilVisible(finder, 200, scrollable: page.first);
    }
    await ensureVisible(finder);
    await pumpAndSettle();
  }

  Future<void> enterName(String name) async {
    await enterText(find.byType(TextField), name);
    await scrollTo(find.text('Find my games'));
    await tapAndSettle(find.text('Find my games'));
  }

  String get location => '${container().read(routerProvider).routeInformationProvider.value.uri}';
}

/// Two games of [name] on Lichess, the last of them lost.
void _addSite(String name) => web.pages['https://lichess.org/api/games/user/$name'] = [
  lichessGame(id: 'aaaaaaaa', white: 'Cleo', black: name),
  lichessGame(id: 'bbbbbbbb', white: name, createdAt: 1766600000000),
].join('\n');

void main() {
  // A day after the last game of these, wherever this runs.
  setUp(() => _now = DateTime.fromMillisecondsSinceEpoch(1766786400000));

  group('at first', () {
    testWidgets('it asks for a name, right on the page, and says what there will be', (
      tester,
    ) async {
      await tester.start();
      _addSite('ada');
      await tester.openAt(_page);
      expect(web.asked, isEmpty);
      for (final text in [
        ...['Who are you?', 'Your name on one of these sites is enough.', 'Your name there'],
        ...['Or choose a PGN file', 'Then you find here', 'Your mistakes', 'What to work on first'],
        ...['Puzzles from your games', 'All your games'],
      ]) {
        expect(find.text(text), findsOneWidget);
      }
      expect(find.textContaining('Sends this name to Lichess, and nothing else'), findsOneWidget);
      expect(find.byType(LastGameCard), findsNothing);

      await tester.enterName('ada');
      expect(find.byType(Dialog), findsNothing);
      expect(tester.isUser('ada'), isTrue);
      expect(find.byType(OwnGamesScreen), findsOneWidget, reason: 'nobody is sent elsewhere');
      expect(find.text('Who are you?'), findsNothing);
      expect(find.textContaining('ada Lichess'), findsOneWidget);
      expect(find.text('Lost to Cleo'), findsOneWidget);
      expect(find.text('Analyse 2 games'), findsOneWidget);
    });

    testWidgets('a name on Chess.com is as good', (tester) async {
      await tester.start();
      const archive = 'https://api.chess.com/pub/player/adele/games/2025/12';
      web.pages.addAll({
        'https://api.chess.com/pub/player/adele/games/archives': '{"archives": ["$archive"]}',
        archive: '{"games": []}',
      });
      await tester.openAt(_page);
      await tester.tapAndSettle(find.text('Chess.com'));
      expect(find.textContaining('Sends this name to Chess.com'), findsOneWidget);
      await tester.enterName('adele');
      expect(tester.isUser('adele', site: GameSite.chessCom), isTrue);
      expect(web.asked.map((it) => it.host).toSet(), {'api.chess.com'});
      // There is such a player, who has not played yet.
      expect(find.text('No games found yet'), findsOneWidget);
    });

    testWidgets('a name that does not exist can be put right, and leaves nothing behind', (
      tester,
    ) async {
      await tester.start();
      _addSite('ada');
      await tester.openAt(_page);
      await tester.enterName('not a name');
      expect(find.textContaining('letters, digits'), findsOneWidget);
      expect(web.asked, isEmpty);

      await tester.enterName('adda');
      expect(find.text('Lichess has no player called adda.'), findsOneWidget);
      expect(tester.container().read(playersProvider), isEmpty);
      // What was wrong is not said about the name that comes next.
      await tester.enterText(find.byType(TextField), 'ad');
      await tester.pumpAndSettle();
      expect(find.textContaining('has no player'), findsNothing);
      // Nor about the other site.
      await tester.enterName('adda');
      await tester.scrollTo(find.text('Chess.com'));
      await tester.tapAndSettle(find.text('Chess.com'));
      expect(find.textContaining('has no player'), findsNothing);
      await tester.tapAndSettle(find.text('Lichess'));

      await tester.enterName('ada');
      expect(tester.isUser('ada'), isTrue);
      expect(tester.container().read(playersProvider), hasLength(1));

      // Somebody may look at the wrong one later. That is not the user.
      _addSite('adda');
      await tester.openAt('/games/players/lichess/adda');
      expect(tester.isUser('adda'), isFalse);
    });

    testWidgets('without a connection it says so, and the same button tries again', (tester) async {
      await tester.start();
      _addSite('ada');
      web.problem = OnlineProblem.notConnected;
      await tester.openAt(_page);
      await tester.enterName('ada');
      expect(
        find.text('Lichess cannot be reached. Is this device connected to the internet?'),
        findsOneWidget,
      );
      expect(tester.container().read(playersProvider), isEmpty);
      web.problem = null;
      await tester.scrollTo(find.text('Find my games'));
      await tester.tapAndSettle(find.text('Find my games'));
      expect(tester.isUser('ada'), isTrue);
    });

    testWidgets('it says that it asks, and does not ask twice', (tester) async {
      await tester.start();
      _addSite('ada');
      web.answering = Completer();
      await tester.openAt(_page);
      await tester.enterName('ada');
      expect(find.text('Asking Lichess…'), findsOneWidget);
      expect(find.text('Find my games'), findsNothing);
      web.answering!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Lost to Cleo'), findsOneWidget);
    });

    testWidgets('a player whom the app knows already is asked about as well', (tester) async {
      await tester.start();
      _addSite('ada');
      tester.players.see(GameSite.lichess, 'ada');
      await tester.openAt(_page);
      expect(web.asked, isEmpty);
      await tester.tapAndSettle(find.text('ada'));
      expect(tester.isUser('ada'), isTrue);
      expect(find.text('Lost to Cleo'), findsOneWidget);
      expect(web.asked.where((it) => it.path == '/api/games/user/ada'), hasLength(1));
    });

    testWidgets('turning the phone keeps the name, the site and the answer', (tester) async {
      await tester.start();
      await tester.openAt(_page);
      await tester.tapAndSettle(find.text('Chess.com'));
      await tester.enterText(find.byType(TextField), 'nobody');
      Future<void> turn(Size size) async {
        tester.view.physicalSize = size * tester.view.devicePixelRatio;
        await tester.pumpAndSettle();
      }

      await turn(Screens.phoneSideways);
      expect(find.text('nobody'), findsOneWidget);
      await tester.scrollTo(find.text('Find my games'));
      await tester.tapAndSettle(find.text('Find my games'));
      expect(find.text('Chess.com has no player called nobody.'), findsOneWidget);
      await turn(Screens.phone);
      expect(find.text('nobody'), findsOneWidget);
      expect(find.text('Chess.com has no player called nobody.'), findsOneWidget);
    });

    testWidgets('whoever comes back while the site is asked can still correct the name', (
      tester,
    ) async {
      await tester.start();
      _addSite('adam');
      _addSite('ada');
      web.answering = Completer();
      await tester.openAt(_page);
      await tester.enterName('adam');
      await tester.openAt('/training');
      await tester.openAt(_page);
      expect(find.widgetWithText(TextField, 'adam'), findsOneWidget);
      expect(find.text('Asking Lichess…'), findsOneWidget);
      await tester.enterName('ada');
      web.answering!.complete();
      await tester.pumpAndSettle();
      expect(tester.isUser('ada'), isTrue);
      expect(tester.isUser('adam'), isFalse);
    });

    testWidgets('somebody who is added as another player later is not the user', (tester) async {
      await tester.start();
      _addSite('ada');
      web.problem = OnlineProblem.notConnected;
      await tester.openAt(_page);
      await tester.enterName('ada');
      web.problem = null;
      tester.container().read(addPlayerProvider)(
        const GamesOfPlayer(GameSite.lichess, 'ada'),
        isUser: false,
      );
      await tester.pumpAndSettle();
      expect(tester.container().read(playersProvider), hasLength(1));
      expect(tester.isUser('ada'), isFalse);
    });

    testWidgets('it lists who the user could be, and has the field for somebody else', (
      tester,
    ) async {
      await tester.start();
      _addSite('ada');
      tester.players.see(GameSite.lichess, 'magnus');
      await tester.openAt(_page);
      expect(find.text('Which of these is you?'), findsOneWidget);
      expect(find.text('magnus'), findsOneWidget);
      await tester.scrollTo(find.text('Somebody else'));
      await tester.enterName('ada');
      expect(tester.isUser('ada'), isTrue);
      expect(tester.isUser('magnus'), isFalse);
      expect(find.text('Lost to Cleo'), findsOneWidget);
    });

    testWidgets('a file is as good as a name', (tester) async {
      await tester.start();
      await tester.openAt(_page);
      await tester.scrollTo(find.text('Or choose a PGN file'));
      await tester.tapAndSettle(find.text('Or choose a PGN file'));
      FakeClipboard(tester.binding.defaultBinaryMessenger).text = operaGame;
      await tester.tapAndSettle(find.text('Paste'));
      await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Import 1 game'));
      expect(web.asked, isEmpty);
      // Whoever the user is, they are in it.
      expect(find.text('Which of these is you?'), findsOneWidget);
      await tester.tapAndSettle(find.text('Paul Morphy'));
      expect(find.text('Won against Duke Karl / Count Isouard'), findsOneWidget);
      expect(find.text('Do you play on Lichess or Chess.com?'), findsOneWidget);
    });

    testWidgets('the puzzles in the games of others are still there', (tester) async {
      await tester.start();
      await tester.openAt(_page);
      expect(find.text('Puzzles'), findsNothing);
      // Of a player whom somebody only looks at.
      tester.players.see(GameSite.lichess, 'ada');
      final game = missedMateGame(link: 'https://lichess.org/abcdefgh');
      final [(:id, isNew: _)] = tester.library.add([game]);
      tester.library.setAnalysis(id, game, missedMateAnalysis());
      await tester.pumpAndSettle();
      await tester.scrollTo(find.text('Puzzles'));
      await tester.tapAndSettle(find.text('Puzzles'));
      expect(find.byType(OwnPuzzlesScreen), findsOneWidget);
    });
  });

  group('later', () {
    testWidgets('it leads to everything about the own games, and that leads back', (tester) async {
      await tester.start(screen: Screens.desktop);
      _addSite('ada');
      tester.beOnLichess('ada');
      tester.addTellingGames();
      await tester.openAt(_page);
      for (final (label, page) in [
        ('Start', TodayScreen),
        ('All games', PlayerScreen),
        ('See the games', TopicScreen),
        ('What they say', PlayerScreen),
        ('Puzzles', OwnPuzzlesScreen),
        ('Your openings', PlayerScreen),
        ('Your ratings', PlayerScreen),
      ]) {
        await tester.scrollTo(find.text(label));
        await tester.tapAndSettle(find.text(label));
        expect(find.byType(page), findsOneWidget, reason: label);
        expect(tester.location, startsWith('$_page/'), reason: label);
        expect(tester.location, isNot(contains('ada')), reason: 'an address has no name in it');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.byType(page), findsNothing, reason: label);
        expect(tester.location, _page, reason: label);
      }
      await tester.tapAndSettle(find.byTooltip('Back to Today'));
      expect(tester.location, '/training');
    });

    testWidgets('it says how many mistakes there are, and how many are known', (tester) async {
      await tester.start();
      tester.library.setSide(tester.addOperaGame(), Side.black);
      await tester.openAt(_page);
      expect(find.text('2 mistakes to repeat'), findsOneWidget);
      expect(find.text('2 in all, none known yet'), findsOneWidget);
      await tester.tapAndSettle(find.text('Start'));
      expect(find.byType(ExerciseLayout), findsOneWidget);
      expect(tester.location, '$_page/mistakes');

      database
        ..execute('UPDATE reviews SET due_at = ?', [
          _now.add(const Duration(days: 3)).millisecondsSinceEpoch,
        ])
        ..execute(
          'UPDATE reviews SET due_at = NULL WHERE rowid = (SELECT min(rowid) FROM reviews)',
        );
      tester.container().read(trainingProvider.notifier).refresh();
      await tester.openAt(_page);
      expect(find.text('Nothing to repeat today'), findsOneWidget);
      expect(find.text('2 in all, 1 known. 1 comes back in 3 days.'), findsOneWidget);
      expect(find.text('Start'), findsNothing);
      // Everything is analysed, so there is no other way to more mistakes than more games.
      expect(find.widgetWithText(FilledButton, 'All your games'), findsOneWidget);
    });

    testWidgets('the last game is one tap from its report', (tester) async {
      await tester.start();
      tester.library.setSide(tester.addOperaGame(), Side.black);
      await tester.openAt(_page);
      expect(find.text('Your last game'), findsOneWidget);
      expect(find.text('Lost to Paul Morphy'), findsOneWidget);
      await tester.scrollTo(find.text('See where it turned'));
      await tester.tapAndSettle(find.text('See where it turned'));
      expect(find.byType(ReportScreen), findsOneWidget);
      expect(tester.location, startsWith('$_page/game/'));
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(OwnGamesScreen), findsOneWidget);
    });

    testWidgets('the last game is analysed first if it was not, and says how far that is', (
      tester,
    ) async {
      await tester.start();
      _addSite('ada');
      tester.beOnLichess('ada');
      await tester.openAt(_page);
      expect(find.text('Blitz · Yesterday'), findsOneWidget);
      await tester.scrollTo(find.text('Analyse this game'));
      await tester.tapAndSettle(find.text('Analyse this game'));
      expect(find.byType(ReportScreen), findsOneWidget);
      final id = tester.library.state.single.id;
      expect(tester.location, '$_page/game/$id');
      expect(tester.container().read(gameAnalyserProvider).waiting, [id]);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.textContaining(RegExp('Blitz · Yesterday · .')), findsOneWidget);
      expect(find.text('See where it turned'), findsOneWidget);
    });

    testWidgets('a game that cannot be read says so', (tester) async {
      await tester.start();
      final broken = jsonDecode(lichessGame(id: 'aaaaaaaa', white: 'ada')) as Map<String, dynamic>;
      web.pages['https://lichess.org/api/games/user/ada'] = jsonEncode({
        ...broken,
        'pgn': '[FEN "nonsense"]\n\n1. e4 *',
      });
      tester.beOnLichess('ada');
      await tester.openAt(_page);
      await tester.scrollTo(find.text('Analyse this game'));
      await tester.tapAndSettle(find.text('Analyse this game'));
      expect(find.byType(OwnGamesScreen), findsOneWidget);
      expect(find.text('This game cannot be read.'), findsOneWidget);
    });

    testWidgets('it is about all games, whatever the filter of the other pages is', (tester) async {
      await tester.start(screen: Screens.desktop);
      tester.addTellingGames();
      await tester.openAt(_page);
      expect(find.byType(MainFinding), findsOneWidget);
      final accuracy = find.textContaining('% accuracy');
      expect(accuracy, findsOneWidget);
      tester
          .container()
          .read(insightFilterProvider(const UserGames()).notifier)
          .select(const InsightFilter(speed: GameSpeed.bullet));
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(MainFinding)).height, greaterThan(100));
      expect(accuracy, findsOneWidget);
      // The page of the finding is about the same games.
      await tester.tapAndSettle(find.text('See the games'));
      expect(find.byType(TopicScreen), findsOneWidget);
      expect(find.byType(MiniBoard), findsWidgets);
    });

    testWidgets('games without a site are enough, and a name can still be added', (tester) async {
      await tester.start();
      _addSite('ada');
      for (final (result, title) in [('1/2-1/2', 'Drew with Bob'), ('*', 'Against Bob')]) {
        final [(:id, isNew: _)] = tester.library.add([
          readGame('[White "I"]\n[Black "Bob"]\n[Result "$result"]\n\n1. e4 $result').game,
        ]);
        tester.library.setSide(id, Side.white);
        await tester.openAt(_page);
        expect(find.text(title), findsOneWidget);
        tester.library.delete(id);
      }
      tester.addManyGames(2);
      await tester.pumpAndSettle();
      expect(find.text('Your ratings'), findsNothing, reason: 'only the sites know them');
      expect(find.text('New games'), findsNothing);
      await tester.tapAndSettle(find.text('Do you play on Lichess or Chess.com?'));
      await tester.enterName('ada');
      expect(tester.isUser('ada'), isTrue);
      expect(find.text('Do you play on Lichess or Chess.com?'), findsNothing);
      await tester.scrollTo(find.text('Your ratings'));
      expect(find.text('Blitz 1498'), findsOneWidget);
    });

    testWidgets('it has the accuracy in the games, in the order in which they were played', (
      tester,
    ) async {
      await tester.start(screen: const Size(412, 1800));
      tester.addManyGames(1);
      await tester.openAt(_page);
      expect(find.text('Your accuracy in games'), findsNothing, reason: 'one says nothing');
      tester.addManyGames(2, side: Side.white);
      await tester.pumpAndSettle();
      expect(find.text('Your accuracy in games'), findsOneWidget);
      expect(find.text('2 November'), findsOneWidget);
      // With a game that has no date, the days would be wrong.
      tester.library.setSide(tester.addOperaGame(), Side.black);
      await tester.pumpAndSettle();
      expect(find.text('2 November'), findsNothing);
    });
  });

  group('new games', () {
    int asked() => web.asked.where((it) => it.path == '/api/games/user/ada').length;

    testWidgets('are looked for when the page opens, and not again within ten minutes', (
      tester,
    ) async {
      await tester.start();
      _addSite('ada');
      tester
        ..beOnLichess('ada')
        ..players.see(GameSite.lichess, 'magnus');
      await tester.openScreen('Games');
      await tester.openScreen('Today');
      expect(web.asked, isEmpty, reason: 'the first page is no reason to ask');
      await tester.openAt(_page);
      expect(asked(), 1);
      expect(web.asked.map((it) => it.path).join(), isNot(contains('magnus')));

      Future<void> comeBack() async {
        await tester.openAt('/training');
        await tester.openAt(_page);
      }

      await comeBack();
      _now = _now.add(const Duration(minutes: 9));
      await comeBack();
      expect(asked(), 1);
      _now = _now.add(const Duration(minutes: 1));
      await comeBack();
      expect(asked(), 2);
      // The button is for whoever cannot wait.
      await tester.tapAndSettle(find.text('New games'));
      expect(asked(), 3);
    });

    testWidgets('are not looked for by a page below it that was opened by its address', (
      tester,
    ) async {
      await tester.start();
      _addSite('ada');
      tester.beOnLichess('ada');
      await tester.openAt('$_page/own');
      expect(web.asked, isEmpty);
      await tester.tapAndSettle(find.byTooltip('Back'));
      expect(asked(), 1);
    });

    testWidgets('change nothing on the page while it waits for them', (tester) async {
      await tester.start();
      _addSite('ada');
      tester
        ..beOnLichess('ada')
        ..addTellingGames();
      web.answering = Completer();
      tester.container().read(routerProvider).go(_page);
      // The button shows that it is looking, and does not stop.
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Won against Duke Karl / Count Isouard'), findsOneWidget);
      // It is all there already.
      List<Rect> places() => [
        for (final it in [MistakesCard, LastGameCard, MainFinding]) tester.getRect(find.byType(it)),
      ];
      final before = places();
      web.answering!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Lost to Cleo'), findsOneWidget);
      expect(places(), before);
    });

    testWidgets('that cannot be had are one line, and that is not asked again at once', (
      tester,
    ) async {
      await tester.start();
      tester
        ..beOnLichess('ada')
        ..addManyGames(12);
      web.problem = OnlineProblem.notConnected;
      await tester.openAt(_page);
      expect(find.textContaining('ada Lichess did not answer'), findsOneWidget);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Start'), findsOneWidget);
      final before = asked();
      await tester.openAt('/training');
      await tester.openAt(_page);
      expect(asked(), before);
      web.problem = OnlineProblem.tooManyRequests;
      await tester.tapAndSettle(find.text('New games'));
      expect(find.textContaining('Lichess asks for a break'), findsOneWidget);
    });

    testWidgets('that could not be asked for are not called none', (tester) async {
      await tester.start();
      tester.beOnLichess('ada');
      web.problem = OnlineProblem.notConnected;
      await tester.openAt(_page);
      expect(find.text('No games found yet'), findsNothing);
      expect(find.text('Your games could not be loaded'), findsOneWidget);
    });

    testWidgets('do not put the button for the engine under a finger', (tester) async {
      await tester.start();
      _addSite('ada');
      tester.beOnLichess('ada');
      web.answering = Completer();
      tester.container().read(routerProvider).go(_page);
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      final button = find.widgetWithText(FilledButton, 'All your games');
      expect(tester.widget<FilledButton>(button).enabled, isFalse);
      web.answering!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Analyse 2 games'), findsOneWidget);
    });

    for (final isLichessLater in [true, false]) {
      testWidgets(
        'are in the order in which they were played, with Lichess ${isLichessLater ? 'later' : 'earlier'}',
        (tester) async {
          await tester.start();
          // On the same day, wherever this runs.
          final onLichess = DateTime(2025, 12, 25, isLichessLater ? 17 : 7);
          final onChessCom = DateTime(2025, 12, 25, 12);
          const archive = 'https://api.chess.com/pub/player/adele/games/2025/12';
          web.pages.addAll({
            'https://lichess.org/api/games/user/ada': lichessGame(
              id: 'aaaaaaaa',
              white: 'ada',
              black: 'Leo',
              createdAt: onLichess.millisecondsSinceEpoch,
            ),
            'https://api.chess.com/pub/player/adele/games/archives': '{"archives": ["$archive"]}',
            archive: jsonEncode({
              'games': [
                chessComGame(
                  id: 1,
                  white: 'adele',
                  black: 'Chris',
                  endTime: onChessCom.millisecondsSinceEpoch ~/ 1000,
                ),
              ],
            }),
          });
          tester
            ..beOnLichess('ada')
            ..players.see(GameSite.chessCom, 'adele')
            ..players.setIsUser(GameSite.chessCom, 'adele', isUser: true);
          await tester.openAt(_page);
          expect(find.text('Won against ${isLichessLater ? 'Leo' : 'Chris'}'), findsOneWidget);
        },
      );
    }

    testWidgets('of all accounts of the user are there together', (tester) async {
      await tester.start();
      web.pages['https://lichess.org/api/games/user/ada_2'] = lichessGame(
        id: 'cccccccc',
        white: 'ada_2',
        black: 'Dan',
        createdAt: 1766750000000,
      );
      _addSite('ada');
      tester
        ..beOnLichess('ada')
        ..beOnLichess('ada_2');
      await tester.openAt(_page);
      expect(find.textContaining('ada Lichess'), findsOneWidget);
      expect(find.textContaining('ada_2 Lichess'), findsOneWidget);
      expect(find.text('Won against Dan'), findsOneWidget);
      expect([
        for (final account in tester.container().read(accountsProvider(const UserGames())))
          tester.container().read(playerGamesProvider(account)).games.length,
      ], unorderedEquals([2, 1]));
    });
  });

  testWidgets('old addresses lead to the pages below this one', (tester) async {
    await tester.start();
    tester.addManyGames(12);
    for (final (old, now, page) in [
      ('/training/mistakes', '$_page/mistakes', TodayScreen),
      ('/training/own', '$_page/own', OwnPuzzlesScreen),
      ('/training/own/other?show=leftOut', '$_page/own/other?show=leftOut', null),
      ('/training/insights', '$_page/insights', PlayerScreen),
      ('/training/insights/plays', '$_page/insights/plays', PlayerScreen),
      ('/training/insights/finding-opening', '$_page/insights/finding-opening', TopicScreen),
    ]) {
      await tester.openAt(old);
      expect(tester.location, now);
      if (page != null) expect(find.byType(page), findsOneWidget, reason: old);
    }
  });

  group('the title has room', () {
    Finder names() => find.descendant(of: find.byType(OwnAccounts), matching: find.byType(Text));

    for (final (name, screen) in [
      ('desktop', Screens.desktop),
      ('phone held sideways', Screens.phoneSideways),
    ]) {
      testWidgets('for four names on a $name', (tester) async {
        await tester.start(screen: screen);
        for (final name in ['ada', 'ada_2', 'somebody_with_a_long_name', 'ada_4']) {
          _addSite(name);
          tester.beOnLichess(name);
        }
        await tester.openAt(_page);
        expect(tester.takeException(), isNull);
        expect(tester.getSize(names()).height, lessThan(kToolbarHeight));
        for (final name in ['ada', 'ada_2', 'somebody_with_a_long_name', 'ada_4']) {
          expect(find.textContaining(RegExp('\\b$name\\b')), findsWidgets);
        }
        expect(
          tester
              .renderObject<RenderParagraph>(
                find.descendant(of: names(), matching: find.byType(RichText)),
              )
              .didExceedMaxLines,
          isFalse,
        );
      });

      testWidgets('for all that is wrong with a site on a $name', (tester) async {
        await tester.start(screen: screen);
        tester.beOnLichess('twenty_letters_or_so');
        for (final problem in [OnlineProblem.tooManyRequests, OnlineProblem.notConnected]) {
          web.problem = problem;
          await tester.openAt(_page);
          await tester.tapAndSettle(find.text('New games'));
          final text = tester.renderObject<RenderParagraph>(
            find.descendant(of: names(), matching: find.byType(RichText)),
          );
          expect(text.didExceedMaxLines, isFalse, reason: problem.name);
        }
      });
    }
  });

  group('on every screen', () {
    for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
      for (final scale in [1.0, 2.0]) {
        testWidgets('there is room for everything on a $name with text at $scale', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await tester.start(screen: screen);
          _addSite('a_name_with_30_letters_and_so_o');
          await tester.openAt(_page);
          expect(tester.takeException(), isNull);
          tester.beOnLichess('a_name_with_30_letters_and_so_o');
          await tester.pumpAndSettle();
          tester.addTellingGames();
          await tester.pumpAndSettle();
          await tester.scrollTo(find.byType(MainFinding));
          await tester.scrollTo(find.text('Your ratings'));
          expect(tester.takeException(), isNull);
          web.problem = OnlineProblem.notConnected;
          tester.container().read(lookForGamesProvider)(const UserGames());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }, variant: platformOf(screen));
      }
    }

    testWidgets('the start of the training is in sight, with a board', (tester) async {
      for (final screen in Screens.all.values) {
        await tester.start(screen: screen);
        if (tester.library.state.isEmpty) tester.addManyGames(12);
        await tester.openAt(_page);
        expect(find.text('Start').hitTestable(), findsOneWidget, reason: '$screen');
        expect(
          find.descendant(of: find.byType(MistakesCard), matching: find.byType(FilledButton)),
          findsOneWidget,
        );
      }
    });
  });

  testWidgets('a screen reader hears the parts of the page', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.start();
    tester.addManyGames(12);
    await tester.openAt(_page);
    expect(find.bySemanticsLabel(RegExp(r'^What they say\s+\d+% accuracy$')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^24 mistakes to repeat|18 mistakes')), findsWidgets);
    handle.dispose();
  });
}

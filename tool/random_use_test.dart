// Uses the app at random, and says what went wrong and after which steps:
//
//     SEEDS=1-20 STEPS=400 flutter test tool/random_use_test.dart
//
// Each seed is one use of the app that is always the same, with a window, a theme and a size of the text of its own.
// With START=/training/woodpecker, it begins there and comes back from time to time, to test one part of the app more.
// It is a test only because that is the way to run an app without a device. It is not in the test folder, because it
// takes as long as you let it.
// ignore_for_file: invalid_use_of_visible_for_testing_member, invalid_use_of_protected_member
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart'
    show Board, Chess, Move, NormalMove, Position, Rank, Role, Setup, Side, Square;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/documents/document_files.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/exercises/exercise_view.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/pictures/picture_sources.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/study_training.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';
import 'package:rooklab/training/woodpecker.dart';
import 'package:rooklab/updates/open_page.dart';

import '../test/flutter_test_config.dart';
import '../test/support/app.dart';
import '../test/support/books.dart';
import '../test/support/engine.dart';
import '../test/support/fake_book.dart';
import '../test/support/games.dart';
import '../test/support/own_puzzles.dart';
import '../test/support/pictures.dart';
import '../test/support/spaced.dart';
import '../test/support/web.dart';
import '../test/support/woodpecker.dart';

final Map<String, String> _settings = Platform.environment;
final int _steps = int.parse(_settings['STEPS'] ?? '300');

/// The part of the app that matters most.
final String? _start = _settings['START'];

/// Where to write each step when it was done. After one that never ends, there is no other way to know which it was.
final File? _told = switch (_settings['TELL']) {
  null || '' => null,
  final path => File(path),
};

void main() =>
    useAtRandom(switch ((_settings['SEEDS'] ?? '1-5').split('-').map(int.parse).toList()) {
      [final only] => [only],
      [final first, final last] => [for (var seed = first; seed <= last; seed++) seed],
      _ => throw const FormatException('SEEDS is one number, or two with a - between them.'),
    });

void useAtRandom(List<int> seeds) {
  // With the fonts of the app. Those of the tests are far wider.
  setUpAll(() => testExecutable(() {}));

  for (final (index, seed) in seeds.indexed) {
    final random = Random(seed);
    final screen = Screens.all.entries.elementAt(seed % Screens.all.length);
    final isWide = screen.value.width >= 1000;
    final platform = isWide
        ? [TargetPlatform.windows, TargetPlatform.macOS, TargetPlatform.linux][random.nextInt(3)]
        : [TargetPlatform.android, TargetPlatform.iOS][random.nextInt(2)];
    testWidgets(
      '$seed${index > 0 && seeds[index - 1] == seed ? ' again' : ''}: ${screen.key}, ${platform.name}',
      (tester) async {
        debugDefaultTargetPlatformOverride = platform;
        final use = _Use(tester, random, screen.value);
        try {
          await use.start();
          for (var i = 0; i < _steps && !use.isOver; i++) {
            await use.step();
          }
          await use.end();
        } finally {
          use.close();
          debugDefaultTargetPlatformOverride = null;
        }
        expect(use.problems, isEmpty);
      },
    );
  }
}

/// One use of the app.
class _Use {
  _Use(this.tester, this.random, this.screen);

  final WidgetTester tester;
  final Random random;
  final Size screen;

  /// What was done, the latest last.
  final trail = <String>[];
  final problems = <String>[];
  final _known = <String>{};
  late final FlutterExceptionHandler? _original = FlutterError.onError;

  /// Nothing can be learnt from what follows many problems.
  bool get isOver => problems.length >= 5;

  List<Override> get _overrides => [
    openPageProvider.overrideWithValue((page) async => random.nextBool()),
    saveFileProvider.overrideWithValue((name, bytes) async => random.nextBool()),
    openFileProvider.overrideWithValue(
      () async => random.nextBool() ? null : Uint8List.fromList([1, 2, 3]),
    ),
    choosePgnFilesProvider.overrideWithValue(
      () async => [
        if (random.nextBool())
          (name: 'Some games.pgn', bytes: utf8.encode('$operaGame\n\n$bookPgn')),
      ],
    ),
    documentFilesProvider.overrideWithValue(_documents),
    documentOpenerProvider.overrideWithValue((_, _) async => _printedBook..isClosed = false),
    chooseBooksProvider.overrideWithValue(
      () async => [if (random.nextBool()) FakeLibrary.fileOf('endings.pdf')],
    ),
    // Only what is not one of the books has to be looked for elsewhere.
    findBoardsProvider.overrideWithValue(
      (picture) async => switch (picture) {
        Picture(width: 40, height: 60) => _printedBook.find(picture),
        _ when random.nextInt(4) == 0 => const [],
        _ => [
          for (final (index, board) in _scanned.indexed)
            foundBoard(board, at: index, unsure: {Square.e4}),
        ],
      },
    ),
    choosePictureProvider.overrideWithValue(_choosePicture),
    takePhotoProvider.overrideWithValue(screen.shortestSide < 1000 ? _choosePicture : null),
  ];

  /// A book with diagrams, which the user can choose again and again.
  final _printedBook = FakeBook(
    boards: {
      for (final page in [1, 2, 5])
        page: [
          printedBoard(
            '8/8/4k3/8/4PK2/8/8/8 w - - 0 1',
            area: const Rect.fromLTWH(0.3, 0.1, 0.4, 0.27),
          ),
          printedBoard(
            '6k1/5ppp/8/8/8/8/5PPP/3R2K1 w - - 0 1',
            area: const Rect.fromLTWH(0.3, 0.6, 0.4, 0.27),
          ),
        ],
    },
  );

  /// The folder with the books, which is still there when the app is opened again.
  final _documents = FakeDocumentFiles();

  /// What the eyes see in every other picture. The second one is not possible in chess.
  static final _scanned = [
    Board.standard,
    Board.parseFen('8/8/8/3K4/4P3/8/8/8'),
    Board.parseFen('8/5k2/8/3K4/4P3/8/8/8'),
  ];
  late final Uint8List _picture;

  Future<Uint8List?> _choosePicture() async => _any([
    null,
    Uint8List.fromList([1, 2, 3]),
    _picture,
    _picture,
  ]);

  T _any<T>(List<T> values) => values[random.nextInt(values.length)];

  Future<void> start() async {
    _original;
    FlutterError.onError = (details) {
      // Nobody sees what happens after the app was closed.
      if (find.byType(Scaffold).evaluate().isEmpty) return;
      // In the middle of a layout, a widget cannot always say what it is.
      String all;
      try {
        all = '$details';
        // ignore: avoid_catching_errors
      } on Error {
        all = '';
      }
      final lines = all.split('\n');
      final cause = lines.indexWhere((line) => line.contains('error-causing widget'));
      final places = [
        if (cause >= 0) ...lines.skip(cause + 1).take(2),
        ...'${details.stack}'
            .split('\n')
            .where((line) => line.contains('package:rooklab') || line.contains('chessground'))
            .take(8),
      ];
      final what = details.exceptionAsString().split('\n');
      _report(
        '${what.first} ${places.firstOrNull?.trim() ?? ''}\n    '
        '${[...what.skip(1).take(5), ...places].join('\n    ')}',
      );
    };
    FakeClipboard(tester.binding.defaultBinaryMessenger).text = _any([
      operaGame,
      'rnbqkbnr/pppppppp/8/8/8/8/PPPPPPPP/RNBQKBNR w KQkq - 0 1',
      'nothing',
    ]);
    tester.platformDispatcher.textScaleFactorTestValue = _any([1, 1, 1.3, 2]);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    storePreferences({
      PreferenceKey.themeMode.storageKey: _any(['light', 'dark']),
    });
    _picture = await pictureOf(tester, _scanned);
    await _open();
    if (random.nextInt(5) > 0) await _fill();
    await _goToStart();
    trail.add('text size ${tester.platformDispatcher.textScaleFactor}');
  }

  Future<void> _open() async {
    // The app starts one when it needs it.
    engine = FakeEngine();
    await tester.startApp(screen: screen, onBoard: false, overrides: _overrides);
    pictures.clipboard = _any([null, _picture]);
    web.pages.addAll({
      for (final name in ['rookie', 'OpenFile'])
        'https://lichess.org/api/games/user/$name': [
          for (var i = 0; i < 12; i++)
            lichessGame(
              id: '${name}0000$i'.substring(0, 8),
              white: i.isEven ? name : 'Opponent $i',
              black: i.isEven ? 'Opponent $i' : name,
              createdAt: 1766700000000 - i * 40000000,
            ),
        ].join('\n'),
    });
  }

  /// Something of each kind.
  Future<void> _fill() async {
    final app = tester.container();
    app.read(playersProvider.notifier)
      ..see(GameSite.lichess, 'OpenFile')
      ..see(GameSite.chessCom, 'quiet_knight')
      ..see(GameSite.lichess, 'rookie')
      ..setIsUser(GameSite.lichess, 'rookie', isUser: random.nextBool());
    tester
      ..addManyGames(9)
      ..addManyGames(12, side: Side.white);
    final training = app.read(trainingProvider.notifier);
    final puzzles = (await tester.runAsync(() => app.read(puzzlesProvider.future)))!;
    for (var i = 0; i < 20; i++) {
      training.finishPuzzle(puzzles[2500 + 60 * i], isSolved: i % 5 != 2);
    }
    training
      ..addOpening(const OpeningLine(Side.white, 'e4 e5 Nf3 Nc6 Bc4 Bc5'))
      ..addOpening(const OpeningLine(Side.black, 'd4 Nf6 c4 g6 Nc3 Bg7'))
      ..finishTrap(Trap.legal, isSolved: true);
    final repertoires = app.read(savedRepertoiresProvider.notifier);
    for (final (name, side, moves) in [
      ('Italian Game', Side.white, '1. e4 e5 2. Nf3 Nc6 3. Bc4 *'),
      ('Against d4', Side.black, '1. d4 Nf6 2. c4 e6 *'),
    ]) {
      final repertoire = Repertoire(side, readGame(moves).game);
      repertoires.add(name, repertoire);
      for (final position in repertoire.positions) {
        training.finishPosition(position, isSolved: true);
      }
    }
    await app.read(bookShelfProvider.notifier).add((name: 'Gems.pgn', bytes: utf8.encode(bookPgn)));
    await tester.addOwnPuzzles(5);
    for (final (name, cycles) in [('New', 0), ('Second time', 2), ('Through', 7)]) {
      final set = [for (var i = 0; i < 6; i++) puzzles[2000 + 100 * cycles + 7 * i]];
      addSet(
        app.read(databaseProvider),
        set,
        name: name,
        cycles: [
          for (var cycle = 1; cycle <= cycles; cycle++)
            [
              for (var i = 0; i < 6; i++)
                // The second one is not over yet.
                if (cycle == 2 && cycles == 2 && i > 2) null else (i - 1) * 9 / cycle,
            ],
        ],
        now: DateTime.now(),
      );
    }
    app.invalidate(woodpeckerProvider);
    // One that is not begun, one with something of everything, and one with nothing to do for now.
    const slips = SpacedPlan(slips: 3, inOneGo: 4, atOnce: 10);
    for (final (name, plan, log) in <(String, SpacedPlan, List<List<Happened>>)>[
      ('Not begun', const SpacedPlan(limit: 60, order: DueOrder.shuffled), []),
      (
        'Under way',
        slips,
        [
          [knew(60), knew(55), knew(40), knew(8)],
          [knew(20), missed(12), knew(11), missed(8), knew(7), missed(5), knew(4)],
          [knew(9), missed(8), knew(3, seconds: 90)],
          [missed(1)],
          [knew(30), (3, SpacedEvent.paused, seconds: 0)],
        ],
      ),
      (
        'Waiting',
        const SpacedPlan(newPlace: NewPlace.between, daysOff: [6, 7]),
        [
          for (var i = 0; i < 9; i++) [knew(0, seconds: 4)],
        ],
      ),
    ]) {
      final set = [for (var i = 0; i < 9; i++) puzzles[3000 + 200 * log.length + 11 * i]];
      addSpacedSet(
        app.read(databaseProvider),
        set,
        name: name,
        themes: log.isEmpty ? {PuzzleTheme.fork, PuzzleTheme.pin, PuzzleTheme.skewer} : const {},
        plan: plan,
        log: {for (final (i, events) in log.indexed) set[i].id: events},
        now: DateTime.now(),
      );
    }
    app.invalidate(spacedProvider);
    await app.read(documentsProvider.notifier).add(FakeLibrary.fileOf('endings.pdf'));
    final folder = app.read(foldersProvider.notifier).add('Endings');
    final studies = app.read(studiesProvider.notifier);
    for (final (index, cards) in [null, ...CardKind.values].indexed) {
      studies.add(
        name: 'Study ${index + 1}',
        game: readGame(
          index.isEven
              ? '[FEN "6k1/5ppp/8/8/8/8/8/R5K1 w - - 0 1"]\n\n1. Ra8#'
              : '1. e4 e5 (1... c5 2. Nf3) 2. Nf3 Nc6 3. Bc4 *',
        ).game,
        side: Side.white,
        cards: cards,
        folder: index > 2 ? folder : null,
        tags: {'tag $index'},
      );
    }
    final cards = app.read(studyCardsProvider.notifier);
    for (final card in app.read(studyCardsProvider).all.take(3).toList()) {
      cards.finish(card, isSolved: random.nextBool());
    }
    database.execute('UPDATE reviews SET due_at = 1');
    training.refresh();
    await _settle();
  }

  void _report(String problem) {
    final key = problem.split('\n').first;
    // The same one again says nothing new.
    if (!_known.add(key)) return;
    final last = trail.length > 14 ? trail.sublist(trail.length - 14) : trail;
    problems.add(key);
    debugPrint('PROBLEM $problem\n  at ${_place()}\n  after\n    ${last.join('\n    ')}\n');
  }

  String _place() {
    if (find.byType(Scaffold).evaluate().isEmpty) return 'no page';
    return '${tester.container().read(routerProvider).routeInformationProvider.value.uri} '
        '${tester.view.physicalSize / 2}';
  }

  Future<void> _settle() async {
    // Not until all is still: some pages never are.
    await tester.pump();
    for (var i = 0; i < 12 && tester.binding.hasScheduledFrame; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // Pictures are read in real time, which stands still otherwise.
    for (var i = 0; i < 20 && find.text('Looking for boards').evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Finder get _buttons => find
      .byWidgetPredicate(
        (widget) =>
            (widget is InkResponse && widget.onTap != null) ||
            (widget is GestureDetector && widget.onTap != null) ||
            widget is Slider ||
            widget is Switch,
      )
      .hitTestable();

  static Offset _centerOf(Element element) {
    final box = element.renderObject! as RenderBox;
    return box.localToGlobal(box.size.center(Offset.zero));
  }

  /// What somebody would call [element].
  static String _nameOf(Element element) {
    final words = <String>[];
    void visit(Element it) {
      switch (it.widget) {
        case Text(:final data, :final textSpan):
          words.add(data ?? textSpan!.toPlainText());
        case Icon(:final icon):
          words.add('icon ${icon?.codePoint.toRadixString(16)}');
      }
      if (words.length < 4) it.visitChildren(visit);
    }

    visit(element);
    final tooltip = element.findAncestorWidgetOfExactType<Tooltip>()?.message;
    return [?tooltip, ...words].join(' | ').replaceAll('\n', ' ');
  }

  Future<void> step() async {
    final watch = Stopwatch()..start();
    final done = trail.length;
    try {
      await _act();
      if (_told case final file?) {
        file.writeAsStringSync(
          '  ${trail.skip(done).join(', ')}\n',
          mode: FileMode.append,
          flush: true,
        );
      }
      await _settle();
      await _closeTooltips();
    } on TestFailure catch (failure) {
      trail.add('(could not: ${'$failure'.split('\n').first})');
      // ignore: avoid_catching_errors
    } on Error catch (error, stack) {
      final places = '$stack'.split('\n').where((line) => line.contains('package:rooklab')).take(6);
      if (places.isEmpty) {
        trail.add('(the tool failed: $error ${'$stack'.split('\n').take(3).join(' ')})');
      } else {
        _report('$error ${places.first}\n    ${places.join('\n    ')}');
      }
    }
    if (watch.elapsed > const Duration(seconds: 6)) _report('This took ${watch.elapsed}.');
    if (find.byType(Scaffold).evaluate().isEmpty) {
      _report('There is no page.');
    } else if (_buttons.evaluate().isEmpty && !await _comesLater()) {
      _report('There is no way on from here.');
    }
  }

  /// On a page that is hidden a tooltip stays open, and hears too late that there is more or less room than before for
  /// a check in Flutter 3.47 ('size == theater.size'). The app that people get has no such check, but here nothing works
  /// after it.
  Future<void> _closeTooltips() async {
    if (!Tooltip.dismissAllToolTips()) return;
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Whether there is something to do once what is loading is there.
  Future<bool> _comesLater() async {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    // The app has a clock of its own here, and takes no taps for a moment after an exercise.
    await tester.pump(kDoubleTapTimeout);
    await _settle();
    return _buttons.evaluate().isNotEmpty;
  }

  Future<void> _goToStart() async {
    if (_start case final start? when start.isNotEmpty) {
      trail.add('open $start');
      tester.container().read(routerProvider).go(start);
      await _settle();
    }
  }

  Future<void> _act() async {
    final dice = random.nextInt(100);
    if (_start != null && random.nextInt(25) == 0) return _goToStart();
    if (dice < 55) return _tap();
    if (dice < 68) return _move();
    if (dice < 74) return _key();
    if (dice < 80) return _drag();
    if (dice < 84) return _type();
    if (dice < 88) return _back();
    if (dice < 91) return _answer();
    if (dice < 93) return _resize();
    if (dice < 95) return _hold();
    if (dice < 97) return _wheel();
    if (dice < 98) return _restart();
    trail.add('wait');
    await tester.pump(const Duration(seconds: 5));
  }

  Future<void> _tap() async {
    final all = _buttons.evaluate().toList();
    if (all.isEmpty) return;
    final button = _any(all);
    trail.add('tap ${_nameOf(button)}');
    await tester.tapAt(_centerOf(button));
    // Twice in a hurry happens too.
    if (random.nextInt(12) == 0) {
      trail.add('  and again');
      await tester.pump(const Duration(milliseconds: 40));
      final box = button.mounted ? button.renderObject : null;
      if (box is RenderBox && box.attached && box.hasSize) {
        await tester.tapAt(box.localToGlobal(box.size.center(Offset.zero)));
      }
    }
  }

  Future<void> _move() async {
    final boards = find.byType(Chessboard).hitTestable().evaluate().toList();
    if (boards.isEmpty) return _tap();
    final board = boards.last.widget as Chessboard;
    final area = tester.getRect(find.byWidget(board));
    Offset centerOf(Square square) {
      final (column, row) = board.orientation == Side.white
          ? (square.file, 7 - square.rank)
          : (7 - square.file, square.rank);
      return area.topLeft + Offset(column + 0.5, row + 0.5) * (area.width / 8);
    }

    final moves = [
      for (final MapEntry(key: from, value: targets) in board.controller.game.validMoves.entries)
        for (final to in targets) NormalMove(from: from, to: to),
    ];
    if (moves.isEmpty || random.nextInt(6) == 0) {
      final square = _any(Square.values);
      trail.add('tap ${square.name}');
      return tester.tapAt(centerOf(square));
    }
    // Hardly anybody would solve an exercise by chance.
    final exercises = find.byType(ExerciseView).hitTestable().evaluate();
    final right = [
      if (exercises.isNotEmpty && random.nextBool())
        for (final move in moves)
          if ((exercises.last.widget as ExerciseView).exercise.line.any(
            (it) => it is NormalMove && it.from == move.from && it.to == move.to,
          ))
            move,
    ];
    final move = _any(right.isEmpty ? moves : right);
    trail.add('move ${move.uci}');
    await tester.tapAt(centerOf(move.from));
    await tester.pump(const Duration(milliseconds: 30));
    await tester.tapAt(centerOf(move.to));
  }

  Future<void> _key() async {
    final key = _any([
      LogicalKeyboardKey.arrowLeft,
      LogicalKeyboardKey.arrowRight,
      LogicalKeyboardKey.arrowUp,
      LogicalKeyboardKey.arrowDown,
      LogicalKeyboardKey.home,
      LogicalKeyboardKey.end,
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.f1,
      LogicalKeyboardKey.keyF,
      LogicalKeyboardKey.keyH,
      LogicalKeyboardKey.keyL,
      LogicalKeyboardKey.keyN,
      LogicalKeyboardKey.keyE,
      LogicalKeyboardKey.delete,
    ]);
    trail.add('key ${key.keyLabel}');
    await tester.sendKeyEvent(key);
  }

  Future<void> _drag() async {
    final all = find.byType(Scrollable).hitTestable().evaluate().toList();
    final place = random.nextBool() || all.isEmpty
        ? Offset(
            random.nextDouble() * tester.view.physicalSize.width / 2,
            random.nextDouble() * tester.view.physicalSize.height / 2,
          )
        : _centerOf(_any(all));
    final way = _any(const [Offset(0, -300), Offset(0, 300), Offset(-250, 0), Offset(250, 0)]);
    trail.add('drag $way from $place');
    await tester.flingFrom(place, way, 900);
  }

  Future<void> _type() async {
    final fields = find.byType(EditableText).hitTestable().evaluate().toList();
    if (fields.isEmpty) return _tap();
    final field = _any(fields);
    final text = _any([
      '',
      'e4',
      'rookie',
      'Nf3',
      'e7e5',
      '  ',
      '1. e4 e5 2. Nf3 *',
      'ä🙂',
      '-3',
      '99999',
    ]);
    trail.add('type "$text"');
    await tester.enterText(find.byElementPredicate((it) => it == field), text);
    if (random.nextBool()) {
      trail.add('  and Enter');
      await tester.testTextInput.receiveAction(TextInputAction.done);
    }
  }

  Future<void> _back() async {
    trail.add('back');
    await tester.binding.handlePopRoute();
  }

  /// The engine says something, right or not.
  Future<void> _answer() async {
    if (!engine.isSearching) return _tap();
    trail.add('the engine answers');
    final moves = _movesIn(engine.position);
    if (moves.isEmpty) return engine.finish('0000');
    final move = _any(moves);
    engine
      ..report(12, ['cp ${random.nextInt(600) - 300} pv $move'])
      ..finish(move);
  }

  /// What can be played in the position that an engine was asked about with this [command]. It is not always the one on
  /// the board: what the other side threatens is a question of its own.
  static List<String> _movesIn(String command) {
    final match = RegExp(r'^position (?:startpos|fen (.*?))(?: moves (.*))?$').firstMatch(command)!;
    Position position = switch (match[1]) {
      null => Chess.initial,
      final fen => Chess.fromSetup(Setup.parseFen(fen), ignoreImpossibleCheck: true),
    };
    for (final move in match[2]?.split(' ') ?? const <String>[]) {
      position = position.play(position.normalizeMove(Move.parse(move)!));
    }
    return [
      for (final MapEntry(key: from, value: targets) in position.legalMoves.entries)
        for (final to in targets.squares)
          if (position.board.roleAt(from) == Role.pawn &&
              (to.rank == Rank.first || to.rank == Rank.eighth))
            '${from.name}${to.name}q'
          else
            '${from.name}${to.name}',
    ];
  }

  /// Not while a menu is open, for the same reason as with tooltips.
  Future<void> _resize() async {
    final overlays = tester.widgetList<OverlayPortal>(
      find.byType(OverlayPortal, skipOffstage: false),
    );
    if (overlays.any((it) => it.controller.isShowing)) return;
    final size = random.nextInt(3) == 0 ? screen : _any(Screens.all.values.toList());
    trail.add('resize to $size');
    tester.resizeTo(size);
  }

  Future<void> _hold() async {
    final all = _buttons.evaluate().toList();
    if (all.isEmpty) return;
    final button = _any(all);
    trail.add('hold ${_nameOf(button)}');
    final finger = await tester.startGesture(_centerOf(button));
    for (var i = 0; i < 9; i++) {
      await tester.pump(const Duration(milliseconds: 110));
    }
    await finger.up();
  }

  Future<void> _wheel() async {
    final place = Offset(
      random.nextDouble() * tester.view.physicalSize.width / 2,
      random.nextDouble() * tester.view.physicalSize.height / 2,
    );
    final way = random.nextBool() ? 120.0 : -120.0;
    trail.add('wheel $way at $place');
    final mouse = TestPointer(random.nextInt(1000) + 100, PointerDeviceKind.mouse)..hover(place);
    for (var i = 0; i < 3; i++) {
      await tester.sendEventToBinding(mouse.scroll(Offset(0, way)));
      await tester.pump(const Duration(milliseconds: 30));
    }
  }

  Future<void> _restart() async {
    trail.add('close the app and open it again');
    await _open();
  }

  /// Leaves the app, and gives it the time to finish what it was doing.
  Future<void> end() async {
    trail.add('close the app');
    final app = tester.container();
    await tester.pumpWidget(const SizedBox());
    // Otherwise the clock of a game would still be running.
    app.dispose();
    await tester.pump(const Duration(minutes: 2));
  }

  void close() => FlutterError.onError = _original;
}

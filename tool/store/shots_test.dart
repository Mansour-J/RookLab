// Takes the pictures of the app that the page in Google Play shows: build/store/shots. README.md says how.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_design.dart';
import 'package:rooklab/chessboard/board_sign.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/games/report_controller.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/training/storm_controller.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_look.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/storage/preferences.dart';

import '../../test/flutter_test_config.dart';
import '../../test/support/app.dart';
import '../film/camera.dart';
import '../film/crew.dart';
import '../film/scenes.dart';
import '../film/sets.dart';

/// Shorter than a real phone, because there is a headline above it.
const _phone = Size(412, 740);

/// There is more on it, and the picture ends before it does.
const _longPhone = Size(412, 1100);

/// As wide as the store wants it for tablets.
const _tablet = Size(1280, 720);

/// The game with a mate threat in the middle, and a mate at the end.
final _game = filmGames.firstWhere((game) => game.id == 'film0054');

/// Black has just threatened mate.
const _threat = 36;

/// A game that was nearly lost before it was won, and the move that nearly lost it.
final _comeback = filmGames.firstWhere((game) => game.id == 'film0045');
const _blunder = 37;

const _marks = [
  MarkKind.undefended,
  MarkKind.mateThreat,
  MarkKind.discoveredAttack,
  MarkKind.pin,
  MarkKind.trapped,
];

final _board = find.byType(BoardView);

/// Some of the boards, with pieces that go with them.
const _looks = [
  ('wood5', 'staunty'),
  ('clouds_bermuda', 'merida'),
  ('smooth_sunset', 'cburnett'),
  ('smooth_violet', 'governor_purple'),
  ('grass1', 'cardinal'),
  ('marino', 'maestro_blue'),
  ('clouds_rose', 'caliente_pink'),
  ('wood9', 'gioco_wood'),
  ('leather4', 'tatiana_wood'),
  ('rainbow_night', 'icon54_neon'),
  ('mono_teal', 'celtic'),
  ('leather2', 'monarchy'),
];

void main() {
  setUpAll(() => testExecutable(() {}));

  for (final screen in [_phone, _tablet]) {
    _shot('threats', screen: screen, preferences: asWhite, (tester, camera) async {
      await _turnOnMarks(tester, MarkPlace.playing);
      await startAgainst(tester, const MaiaOpponent(1500));
      final moves = [for (final node in _game.game.toEnd().moves) node.move.uci];
      await playAgainst(tester, camera, moves.take(_threat).join(' '), films: false);
    });
    _shot('puzzle', screen: screen, only: 'uOZqs', (tester, camera) async {
      await trainForWeeks(tester);
      await tester.openAt('/training/puzzles');
      await _readFiles(tester, camera);
      await solve(tester, camera, films: false);
    });
    _shot('coach', screen: screen, preferences: withCoach, (tester, camera) async {
      await prepareBlunder(tester, camera);
      await tester.tapMoves([blunder]);
      await camera.wait(3);
      expect(tester.app.read(playProvider)!.isPaused, isTrue);
    });
  }
  for (final screen in [_longPhone, _tablet]) {
    _shot('bots', screen: screen, preferences: asWhite, (tester, camera) async {
      await tester.openAt('/play');
      await tester.tapAndSettle(find.text('Bots'));
      await tester.tapAndSettle(find.text('Mirage'));
    });
    _shot('report', screen: screen, (tester, camera) async {
      final [id, ...] = tester.keep([_comeback]);
      await tester.openAt('/games/$id');
      tester.app.read(reportProvider(id).notifier).goToMove(_blunder);
    });
  }
  _shot('today', screen: _longPhone, (tester, camera) async {
    await keepEverything(tester);
    await tester.openAt('/training');
  });
  _shot('spaced', screen: _longPhone, (tester, camera) async {
    final id = await keepSpaced(tester);
    await tester.openAt('/training/spaced/$id');
  });
  _shot('storm', screen: _phone, seed: 3, (tester, camera) async {
    await tester.openAt('/training/storm');
    await camera.wait(1);
    for (var moves = 0; moves < 40; moves++) {
      final exercise = tester.app.read(stormProvider).run!.exercise;
      if (exercise.isUsersTurn) {
        await tester.app.read(stormProvider.notifier).attempt(exercise.solution.move);
      }
      await camera.wait(1.6);
    }
  });
  _shot('analysis', screen: _tablet, (tester, camera) async {
    await _turnOnMarks(tester, MarkPlace.analysing);
    await tester.openAt(boardLocation);
    final game = readGame(operaGame).game.toEnd();
    await tester.show(game.goTo(game.moves[22]));
    await tester.tapAndSettle(find.widgetWithText(OutlinedButton, 'Engine'));
    await camera.wait(8);
  });

  _shot('board', screen: _phone, part: _board, (tester, camera) async {
    await _turnOnMarks(tester, MarkPlace.analysing);
    await tester.openAt(boardLocation);
    await tester.show(_game.game.toStart().goAlong(List.filled(_threat, 0)));
  });
  for (final kind in [MarkKind.mateThreat, MarkKind.undefended, MarkKind.pin]) {
    final sign = find.byWidgetPredicate((it) => it is SignView && it.sign.icon == kind.sign().icon);
    _shot('sign-${kind.name}', screen: _longPhone, part: sign, (tester, camera) async {
      await tester.openAt('/play/options/marks');
      await tester.scrollUntilVisible(sign, 200, scrollable: find.byType(Scrollable).last);
    });
  }
  for (final (index, (board, pieces)) in _looks.indexed) {
    _shot('look-${index + 1}', screen: _phone, part: _board, (tester, camera) async {
      await tester.openAt(boardLocation);
      final game = readGame(operaGame).game.toEnd();
      await tester.show(game.goTo(game.moves[18]));
      await showDesign(
        tester,
        BoardDesign.values.firstWhere((it) => it.name == board),
        PieceDesign.values.firstWhere((it) => it.name == pieces),
      );
      await _readFiles(tester, camera);
    });
  }
}

Future<void> _turnOnMarks(WidgetTester tester, MarkPlace place) async {
  final settings = tester.app.read(markSettingsProvider.notifier);
  for (final kind in _marks) {
    await settings.turnOnAt(place, kind);
  }
}

/// Waits for what the app reads from files. Time that is only played does not help there.
Future<void> _readFiles(WidgetTester tester, Camera camera) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await camera.wait(0.3);
  }
}

/// Shows something, and takes a picture of it that is sharp enough for the store. If there is a [part], only that is on
/// it.
void _shot(
  String name,
  Future<void> Function(WidgetTester tester, Camera camera) show, {
  required Size screen,
  Map<PreferenceKey, Object> preferences = const {},
  String? only,
  int seed = 1,
  Finder? part,
}) {
  final file = part == null ? '${screen == _tablet ? 'tablet' : 'phone'}-$name' : name;
  act(
    file,
    (tester, camera) async {
      await show(tester, camera);
      // A sign is small, and the store shows it large.
      final density = switch (screen) {
        _tablet => 2.0,
        _longPhone when part != null => 12.0,
        _ => 5.0,
      };
      tester.view
        ..devicePixelRatio = density
        ..physicalSize = screen * density;
      await tester.pumpAndSettle();
      await camera.wait(0.6);
      if (part == _board) await _readFiles(tester, camera);
      await tester.runAsync(() async {
        final view = tester.binding.renderViews.single;
        final place = part == null ? Offset.zero & screen : tester.getRect(part);
        final picture = await (view.debugLayer! as OffsetLayer).toImage(
          place.topLeft * density & place.size * density,
        );
        final png = await picture.toByteData(format: ui.ImageByteFormat.png);
        picture.dispose();
        File('build/store/shots/$file.png')
          ..parent.createSync(recursive: true)
          ..writeAsBytesSync(png!.buffer.asUint8List());
      });
    },
    screen: screen,
    preferences: preferences,
    only: only,
    seed: seed,
  );
}

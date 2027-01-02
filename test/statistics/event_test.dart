import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/features/play/game_setup.dart' show StockfishOpponent;
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/storage/own_puzzle_table.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/updates/update_installer.dart';

void main() {
  final opponents = [
    for (final rating in [600, 1000, 1400, 1800, 2200, 2600]) CountedOpponent.maia(rating),
    for (final character in Character.values)
      for (final rating in [600, 2200]) CountedOpponent.character(character, rating),
    for (final classic in Classic.values)
      for (var level = 1; level <= classic.levels; level++) CountedOpponent.classic(classic, level),
    for (var level = 1; level <= StockfishOpponent.levels; level++)
      CountedOpponent.stockfish(level),
  ];

  /// Every event with everything that the app can say about it. An event refuses to be made with anything
  /// that is not allowed for it.
  final events = [
    for (final days in [0, 1, 6, 7, 29, 30, 5000]) Event.visitStart(days: days),
    for (final minutes in Event.visitMarks) Event.visitContinue(minutes),
    for (final area in Area.values) Event.areaUse(area),
    for (final download in Download.values)
      for (final outcome in DownloadOutcome.values) Event.downloadFinish(download, outcome),
    for (final problem in DownloadProblem.values) Event.downloadFail(problem),
    for (final site in GameSite.values)
      for (final problem in OnlineProblem.values) Event.siteFail(site, problem),
    for (final problem in UpdateProblem.values) Event.updateFail(problem),
    for (final problem in OnlineProblem.values) Event.feedbackFail(problem),
    for (final part in Part.values) Event.fail(part),
    for (final item in Item.values) ...[Event.itemRemove(item), Event.changeUndo(item)],
    for (final site in [...GameSite.values, null]) Event.sourceAdd(site),
    for (final site in GameSite.values) Event.playerClaim(site),
    for (final games in Event.analysisMarks) Event.analysisFinish(games),
    for (final isOwn in [true, false]) Event.reportOpen(isOwn: isOwn),
    Event.practiceStart(),
    for (final opponent in opponents) ...[
      for (final start in GameStart.values)
        for (final hasClock in [true, false])
          Event.gameStart(opponent, start: start, hasClock: hasClock),
      for (final result in GameResult.values)
        for (final moves in [0, 9, 10, 29, 30, 59, 60, 400])
          Event.gameFinish(opponent, result: result, moves: moves),
    ],
    for (final kind in TrainingKind.values.where((it) => it != TrainingKind.repertoire))
      for (final isSolved in [true, false])
        for (final rating in [null, 400, 999, 1000, 1399, 1400, 1800, 2200, 3300])
          for (final place in ExercisePlace.values)
            Event.exerciseFinish(kind, isSolved: isSolved, rating: rating, place: place),
    for (final kind in RunKind.values)
      for (final score in [0, 4, 5, 9, 10, 20, 40, 90])
        for (final end in RunEnd.values) Event.runFinish(kind, score: score, end: end),
    for (final isSolved in [true, false]) ...[
      Event.woodpeckerPuzzle(isSolved: isSolved, rating: 1500),
      Event.spacedPuzzle(isSolved: isSolved, rating: 1500),
    ],
    for (var number = 1; number <= 12; number++) Event.cycleFinish(number),
    for (final way in LearnWay.values) Event.openingLearn(way),
    for (final status in PuzzleStatus.values) Event.puzzleDecide(status),
    for (final number in [0, 1, 2, 4, 5, 64]) ...[
      Event.pictureRead(boards: number),
      Event.positionUse(corrections: number),
    ],
    Event.feedbackOpen(),
    Event.feedbackSend(),
  ];

  test('counts nothing that is not in the list', () {
    expect({for (final event in events) event.kind}, EventKind.values.toSet());
    for (final event in events) {
      final MapEntry(:key, :value) = {event.kind: event.toJson()}.entries.single;
      final allowed = {for (final property in key.properties) property.key: property.allowed};
      expect(allowed.keys, containsAll(value.keys), reason: '$event');
      value.forEach((name, value) => expect(allowed[name], contains(value), reason: '$event'));
    }
  });

  test('lists nothing that is never said', () {
    for (final property in Property.values) {
      final said = {for (final event in events) ?event.toJson()[property.key]};
      expect(said, containsAll(property.allowed), reason: property.key);
    }
  });

  test('says so little that it fits many people', () {
    for (final property in Property.values) {
      expect(property.allowed.length, lessThan(25), reason: property.key);
    }
    expect(EventKind.values.length, lessThanOrEqualTo(25));
  });

  test('names everything in the same way', () {
    for (final kind in EventKind.values) {
      expect(kind.key, matches(r'^(app|games|play|training|scan|settings):[a-z]+_[a-z]+$'));
    }
    for (final property in Property.values) {
      expect(property.key, matches(r'^[a-z]+(_[a-z]+)*$'));
      if (property.allowed.contains(true)) expect(property.key, matches(r'^(is|has)_'));
      for (final value in property.allowed.whereType<String>()) {
        expect(value, matches(r'^([a-z]+(_?[a-z0-9]+)*|\d+(-\d+)?\+?)$'));
      }
    }
  });

  test('makes ranges of numbers', () {
    Object? daysOf(int days) => Event.visitStart(days: days).toJson()['days_of_use'];
    expect([0, 1, 6, 7, 29, 30, 900].map(daysOf), [
      '0',
      '1-6',
      '1-6',
      '7-29',
      '7-29',
      '30+',
      '30+',
    ]);
    // The clock of the device may have been wrong.
    expect(daysOf(-3), '0');
  });
}

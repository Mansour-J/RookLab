import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/storage/backup.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/spaced_table.dart' show SpacedEvent, SpacedPlan;
import 'package:rooklab/storage/study_table.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/exercise.dart';
import 'package:rooklab/training/memory.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/spaced_repetition.dart' show SpacedStage;
import 'package:rooklab/training/training.dart';

/// Something to know about a study. It comes back when it is due, on its own.
final class StudyCard {
  StudyCard._(this.study, this.name, this._start, List<StudyLogRow> log) {
    for (final row in log) {
      if (row.event == CardEvent.restarted) {
        _memory = null;
        _last = null;
        continue;
      }
      final answer = row.event == CardEvent.solved ? SpacedEvent.solved : SpacedEvent.missed;
      _memory =
          _memory?.after(answer, elapsed: math.max(0, daysBetween(_last!.at, row.at))) ??
          Memory.first(answer);
      _last = row;
    }
  }

  final Study study;

  /// What it asks, in a form that stays the same when other moves come into the study. Empty if there is only one.
  final String name;

  final Exercise Function()? _start;

  Memory? _memory;
  StudyLogRow? _last;

  /// Null for a goal, which is played against the computer.
  Exercise? start() => _start?.call();

  /// How many days it could stay away. Zero as long as it is new.
  int get _length => switch (_memory) {
    final memory? => math.min(memory.breakFor(const SpacedPlan().recall), 3650),
    null => 0,
  };

  SpacedStage get stage => switch (_length) {
    0 => SpacedStage.fresh,
    < daysOfLearning => SpacedStage.learning,
    < daysOfMastery => SpacedStage.known,
    _ => SpacedStage.mastered,
  };

  bool get isNew => _memory == null;

  /// The day on which it comes back. Null as long as it is new.
  late final DateTime? dueOn = switch (_last) {
    final last? => dayAfter(dayOf(last.at), last.event == CardEvent.solved ? _length : 1),
    null => null,
  };

  bool isDueOn(DateTime day) => !(dueOn?.isAfter(day) ?? true);
}

/// The cards of all studies that are trained.
final class StudyCards {
  StudyCards(List<StudyCard> all) : all = List.unmodifiable(all);

  final List<StudyCard> all;

  late final Map<String, List<StudyCard>> _byStudy = () {
    final map = <String, List<StudyCard>>{};
    for (final card in all) {
      (map[card.study.id] ??= []).add(card);
    }
    return map;
  }();

  List<StudyCard> of(String study) => _byStudy[study] ?? const [];

  /// What is due on a [day] or was before, that which has been waiting the longest first.
  List<StudyCard> dueOn(DateTime day) => _sorted([
    for (final card in all)
      if (card.isDueOn(day)) card,
  ]);

  /// What to train of these [studies] on a [day]: first what is due, and then what is new. If that is nothing, all that
  /// there is, because the user wants to train it now.
  List<StudyCard> trainingOf(Iterable<String> studies, DateTime day) {
    final cards = [for (final study in studies) ...of(study)];
    final now = [
      ..._sorted(cards.where((it) => it.isDueOn(day))),
      ...cards.where((it) => it.isNew),
    ];
    return now.isEmpty ? _sorted(cards) : now;
  }

  /// Dart does not promise that equal ones stay in their order.
  static List<StudyCard> _sorted(Iterable<StudyCard> cards) {
    final sorted = [for (final (place, card) in cards.indexed) (place: place, card: card)]
      ..sort((a, b) {
        final byDay = a.card.dueOn!.compareTo(b.card.dueOn!);
        return byDay != 0 ? byDay : a.place - b.place;
      });
    return [for (final (place: _, :card) in sorted) card];
  }
}

final studyCardsProvider = NotifierProvider<StudyTraining, StudyCards>(StudyTraining.new);

class StudyTraining extends Notifier<StudyCards> {
  StudyTable get _table => StudyTable(ref.read(databaseProvider));

  /// The questions of a study, as long as it stays the same. To find them, all of its moves have to be read.
  final _questions = Expando<List<({String name, Exercise Function()? start})>>();

  final _random = math.Random();

  @override
  StudyCards build() {
    ref
      ..watch(studiesProvider)
      ..watch(restoredProvider);
    return _read();
  }

  StudyCards _read() {
    final log = <(String, String), List<StudyLogRow>>{};
    for (final row in _table.readLog()) {
      (log[(row.study, row.card)] ??= []).add(row);
    }
    return StudyCards([
      for (final study in ref.read(studiesProvider))
        if (study.cards != null)
          for (final (:name, :start) in _questions[study] ??= _questionsIn(study))
            StudyCard._(study, name, start, log[(study.id, name)] ?? const []),
    ]);
  }

  List<({String name, Exercise Function()? start})> _questionsIn(Study study) {
    final repertoire = Repertoire(study.side, study.game);
    final lines = repertoire.lines;
    return switch (study.cards!) {
      CardKind.opening => [
        for (final position in repertoire.positions) (name: position.name, start: position.start),
      ],
      CardKind.lines => [
        for (final line in lines)
          (name: line.line.map((move) => move.uci).join(' '), start: () => line),
      ],
      CardKind.oneLine => [
        if (lines.isNotEmpty) (name: '', start: () => lines[_random.nextInt(lines.length)]),
      ],
      CardKind.goal => [if (!study.game.start.position.isGameOver) (name: '', start: null)],
    };
  }

  /// Remembers how it went, which says when it comes back.
  void finish(StudyCard card, {required bool isSolved}) =>
      _add([card], isSolved ? CardEvent.solved : CardEvent.missed);

  /// Lets the user learn a study anew.
  void restart(String study) => _add([
    for (final card in state.of(study))
      if (!card.isNew) card,
  ], CardEvent.restarted);

  void _add(List<StudyCard> cards, CardEvent event) {
    final now = ref.read(clockProvider)();
    for (final card in cards) {
      _table.addToLog((study: card.study.id, card: card.name, event: event, at: now));
    }
    state = _read();
    ref.read(trainingProvider.notifier).refresh();
  }
}

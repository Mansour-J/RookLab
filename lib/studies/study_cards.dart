import 'dart:convert';

/// What the training asks about a study. The names are stored. Never change them.
enum CardKind {
  /// What to play in each position in which it is the user's turn. Each comes back on its own.
  opening,

  /// Every line, from the first position to its end.
  lines,

  /// One line, chosen at random each time.
  oneLine,

  /// Playing on against the computer, until a [StudyGoal] is reached.
  goal,
}

/// What the user wants to reach. The names are stored. Never change them.
enum GoalAim { mate, win, hold }

/// The aim of a study with cards of the kind [CardKind.goal].
final class StudyGoal {
  const StudyGoal(this.aim, {this.moves = 10});

  /// Understands what [write] writes. Something that nobody knows is as usual.
  factory StudyGoal.parse(String? text) {
    const usual = StudyGoal(GoalAim.win);
    Object? json;
    try {
      json = jsonDecode(text ?? '');
    } on FormatException {
      return usual;
    }
    return switch (json) {
      {'aim': final String aim, 'moves': final int moves} => StudyGoal(
        GoalAim.values.asNameMap()[aim] ?? usual.aim,
        moves: moves.clamp(moveChoices.first, moveChoices.last),
      ),
      _ => usual,
    };
  }

  final GoalAim aim;

  /// After so many moves of the user it is decided whether they have reached it. For a mate, it is how many they have.
  final int moves;

  static const moveChoices = [3, 5, 10, 15, 20, 30, 50];

  String write() => jsonEncode({'aim': aim.name, 'moves': moves});

  @override
  bool operator ==(Object other) => other is StudyGoal && other.aim == aim && other.moves == moves;

  @override
  int get hashCode => Object.hash(aim, moves);
}

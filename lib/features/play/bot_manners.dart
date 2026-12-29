import 'dart:collection';

import 'package:dartchess/dartchess.dart' show Position;

/// What the user and the opponent say about a draw. It is forgotten with the next move.
enum DrawTalk {
  /// The opponent offers one.
  offered,

  /// The user offers one, and has no answer yet.
  asked,

  /// The opponent declines, because the game is still open.
  tooEarly,

  /// The opponent declines, because it likes its own position better.
  standsBetter,
}

/// What an opponent makes of the game, apart from its moves: when it resigns, offers a draw, and takes one.
///
/// It goes by what Stockfish thinks, because no other opponent knows how it stands. The numbers come from 120
/// games between bots, which `tool/bot_manners.dart` has counted.
class BotManners {
  /// The game is lost when the user was this likely to win for [_lostTurns]. That is about twelve pawns.
  static const _lost = 0.99;
  static const _lostTurns = 3;

  /// How far from even the chances can be in a game that nobody will win. It is a third of a pawn.
  static const _level = 0.031;
  static const _levelTurns = 8;

  static const _firstOffer = 41;
  static const _movesBetweenOffers = 20;

  /// The opponent takes a draw when the user is this likely to win, and does not when they are this unlikely.
  static const _worse = 0.6;
  static const _better = 0.45;

  /// In between, it takes a draw from this move on.
  static const _firstDraw = 30;
  static const _movesBetweenQuestions = 10;

  /// How likely the user was to win, from 0 to 1, by the number of moves before that. Only for the positions
  /// in which the user had to move, and only for those that were judged.
  final _chances = SplayTreeMap<int, double>();

  /// From which move on the opponent can offer a draw, and the user.
  var _nextOffer = _firstOffer;
  var _nextQuestion = 0;

  /// Whether it matters how [position] stands, in which the user has to move.
  bool needsJudgement(Position position, {required bool resigns, required bool offersDraws}) =>
      resigns || offersDraws && position.fullmoves > _nextOffer - _levelTurns;

  /// Takes note of how likely the user is to win after [count] moves, when they have to move.
  void judge(int count, double chances) => _chances[count] = chances;

  /// Forgets what came after the first [count] moves.
  void goBackTo(int count) => _chances.removeWhere((moves, _) => moves > count);

  /// Whether the opponent may want to resign.
  bool get looksLost => _wereLast(_lostTurns, isLost);

  /// Whether the opponent stood better than that in any of the positions that were judged.
  bool get hadHope => _chances.values.any((chances) => !isLost(chances));

  /// Whether nobody would play on for the opponent when the user has these [chances].
  static bool isLost(double chances) => chances >= _lost;

  /// Whether the opponent offers a draw now that the user has to move in [position]. It remembers that.
  bool offersDraw(Position position) {
    final move = position.fullmoves;
    bool isLevel(double chances) => (chances - 0.5).abs() <= _level;
    if (move < _nextOffer || !_wereLast(_levelTurns, isLevel)) return false;
    _nextOffer = move + _movesBetweenOffers;
    return true;
  }

  /// From which move on the user can offer a draw again. Null if they can do that in [position].
  int? nextQuestion(Position position) => position.fullmoves < _nextQuestion ? _nextQuestion : null;

  /// Why the opponent declines when the user offers a draw in [position] and has these [chances]. Null if it
  /// accepts.
  DrawTalk? decline(Position position, double chances) {
    final move = position.fullmoves;
    _nextQuestion = move + _movesBetweenQuestions;
    return switch (chances) {
      < _better => DrawTalk.standsBetter,
      < _worse when move < _firstDraw => DrawTalk.tooEarly,
      _ => null,
    };
  }

  bool _wereLast(int turns, bool Function(double chances) test) =>
      _chances.length >= turns && _chances.values.skip(_chances.length - turns).every(test);
}

import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/features/play/bot_manners.dart';

Position _atMove(int number) =>
    Chess.fromSetup(Setup.parseFen('4k3/8/8/8/8/8/8/R3K3 w Q - 0 $number'));

void main() {
  /// As if the user had these chances on their turns, one after the other.
  BotManners after(List<double> chances) {
    final manners = BotManners();
    for (final (turn, chance) in chances.indexed) {
      manners.judge(2 * turn, chance);
    }
    return manners;
  }

  test('a game is lost after three turns without hope', () {
    expect(after([0.99, 0.995, 1]).looksLost, isTrue);
    expect(after([0.2, 0.99, 0.99, 0.99]).looksLost, isTrue);
    expect(after([0.99, 0.99]).looksLost, isFalse);
    expect(after([0.99, 0.99, 0.98]).looksLost, isFalse);
    expect(after([0.99, 0.99, 0.5, 0.99, 0.99]).looksLost, isFalse);
    expect(after([0.01, 0.01, 0.01]).looksLost, isFalse);
  });

  test('it was not always lost', () {
    expect(after([0.98, 0.99, 0.99, 0.99]).hadHope, isTrue);
    expect(after([0.99, 0.99, 0.99]).hadHope, isFalse);
  });

  test('what came later is forgotten when the game goes back', () {
    final manners = after([0.99, 0.99, 0.99])..goBackTo(2);
    expect(manners.looksLost, isFalse);
    manners.judge(4, 0.99);
    expect(manners.looksLost, isTrue);
  });

  test('a turn counts once, however often it is judged', () {
    final manners = BotManners()
      ..judge(0, 0.99)
      ..judge(0, 0.99)
      ..judge(0, 0.99);
    expect(manners.looksLost, isFalse);
  });

  test('a draw is offered late, and when the game was level for long', () {
    final level = [for (var turn = 0; turn < 8; turn++) turn.isEven ? 0.47 : 0.53];
    expect(after(level).offersDraw(_atMove(40)), isFalse);
    expect(after(level).offersDraw(_atMove(41)), isTrue);
    expect(after(level.sublist(1)).offersDraw(_atMove(41)), isFalse);
    expect(after([...level, 0.54]).offersDraw(_atMove(41)), isFalse);
    expect(after([0.9, ...level]).offersDraw(_atMove(41)), isTrue);
  });

  test('and then not again for a good while', () {
    final manners = after(List.filled(8, 0.5));
    expect(manners.offersDraw(_atMove(45)), isTrue);
    for (var move = 45; move < 65; move++) {
      expect(manners.offersDraw(_atMove(move)), isFalse);
    }
    expect(manners.offersDraw(_atMove(65)), isTrue);
  });

  test('nobody has to judge what does not matter', () {
    bool needs(int move, {bool resigns = false, bool offersDraws = false}) =>
        BotManners().needsJudgement(_atMove(move), resigns: resigns, offersDraws: offersDraws);
    expect(needs(60), isFalse);
    expect(needs(1, resigns: true), isTrue);
    expect(needs(33, offersDraws: true), isFalse);
    expect(needs(34, offersDraws: true), isTrue);

    final manners = after(List.filled(8, 0.5));
    expect(manners.offersDraw(_atMove(50)), isTrue);
    for (final (move, isNeeded) in [(51, false), (62, false), (63, true)]) {
      expect(
        manners.needsJudgement(_atMove(move), resigns: false, offersDraws: true),
        isNeeded,
        reason: '$move',
      );
    }
  });

  test('an offer of the user is taken when it is a good one', () {
    DrawTalk? answer(int move, double chances) => BotManners().decline(_atMove(move), chances);
    expect(answer(5, 0.7), isNull);
    expect(answer(5, 0.5), DrawTalk.tooEarly);
    expect(answer(5, 0.3), DrawTalk.standsBetter);
    expect(answer(30, 0.7), isNull);
    expect(answer(30, 0.5), isNull);
    expect(answer(30, 0.3), DrawTalk.standsBetter);
  });

  test('the user cannot ask again at once', () {
    final manners = BotManners();
    expect(manners.nextQuestion(_atMove(12)), isNull);
    manners.decline(_atMove(12), 0.5);
    expect(manners.nextQuestion(_atMove(12)), 22);
    expect(manners.nextQuestion(_atMove(21)), 22);
    expect(manners.nextQuestion(_atMove(22)), isNull);
  });
}

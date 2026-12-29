import 'package:dartchess/dartchess.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/features/play/bot_manners.dart';

Position _atMove(int number) =>
    Chess.fromSetup(Setup.parseFen('4k3/8/8/8/8/8/8/R3K3 w Q - 0 $number'));

void main() {
  final level = [for (var turn = 0; turn < 8; turn++) turn.isEven ? 0.47 : 0.53];

  test('a game is lost after three turns without hope', () {
    expect(BotManners.looksLost([0.99, 0.995, 1]), isTrue);
    expect(BotManners.looksLost([0.2, 0.99, 0.99, 0.99]), isTrue);
    expect(BotManners.looksLost([0.99, 0.99]), isFalse);
    expect(BotManners.looksLost([0.99, 0.99, 0.98]), isFalse);
    expect(BotManners.looksLost([0.99, 0.99, 0.5, 0.99, 0.99]), isFalse);
    expect(BotManners.looksLost([0.01, 0.01, 0.01]), isFalse);
  });

  test('a draw is offered late, and when the game was level for long', () {
    bool offers(int move, List<double> chances) => BotManners().offersDraw(_atMove(move), chances);
    expect(offers(40, level), isFalse);
    expect(offers(41, level), isTrue);
    expect(offers(41, level.sublist(1)), isFalse);
    expect(offers(41, [...level, 0.54]), isFalse);
    expect(offers(41, [0.9, ...level]), isTrue);
  });

  test('and then not again for a good while', () {
    final manners = BotManners();
    expect(manners.offersDraw(_atMove(45), level), isTrue);
    for (var move = 45; move < 65; move++) {
      expect(manners.offersDraw(_atMove(move), level), isFalse);
    }
    expect(manners.offersDraw(_atMove(65), level), isTrue);
  });

  test('nobody has to judge what does not matter', () {
    bool needs(int move, {bool resigns = false, bool offersDraws = false}) =>
        BotManners().needsJudgement(_atMove(move), resigns: resigns, offersDraws: offersDraws);
    expect(needs(60), isFalse);
    expect(needs(1, resigns: true), isTrue);
    expect(needs(33, offersDraws: true), isFalse);
    expect(needs(34, offersDraws: true), isTrue);

    final manners = BotManners();
    expect(manners.offersDraw(_atMove(50), level), isTrue);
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

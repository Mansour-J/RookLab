import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

// What is different when two bots play each other.

/// The two that the user chose the last time. They have nothing to do with the opponent of the user.
final botChoices = {
  Side.white: OpponentChoices(
    kind: PreferenceKey.playWhiteOpponent,
    maiaRating: PreferenceKey.playWhiteRating,
    stockfishLevel: PreferenceKey.playWhiteLevel,
    bot: PreferenceKey.playWhiteBot,
    characterRating: PreferenceKey.playWhiteBotRating,
    classicLevel: PreferenceKey.playWhiteBotLevel,
    // The two should not be the same from the start.
    usualKind: OpponentKind.bots,
  ),
  Side.black: OpponentChoices(
    kind: PreferenceKey.playBlackOpponent,
    maiaRating: PreferenceKey.playBlackRating,
    stockfishLevel: PreferenceKey.playBlackLevel,
    bot: PreferenceKey.playBlackBot,
    characterRating: PreferenceKey.playBlackBotRating,
    classicLevel: PreferenceKey.playBlackBotLevel,
  ),
};

/// How long a move takes at least, so that it can be followed.
enum MatchSpeed {
  slow(Duration(seconds: 3)),
  normal(Duration(milliseconds: 1500)),
  fast(Duration(milliseconds: 500));

  const MatchSpeed(this.shortestMove);

  final Duration shortestMove;

  String inWords(AppLocalizations l10n) => switch (this) {
    slow => l10n.speedSlow,
    normal => l10n.speedNormal,
    fast => l10n.speedFast,
  };
}

final matchSpeedProvider = SettingProvider<MatchSpeed>(
  () => Setting(
    PreferenceKey.playSpeed,
    choices: MatchSpeed.values.asNameMap(),
    fallback: MatchSpeed.normal,
  ),
);

/// After so many moves of each side it is a draw, as in `tool/bot_match.dart`.
const maxBotMoves = 150;

/// Why it is a draw, although there are legal moves. Bots do not claim one, and some never get anywhere.
EndReason? drawBetweenBots(Game game) => switch (game.status) {
  GameOngoing(:final drawClaims) when drawClaims.isNotEmpty => EndReason.claim,
  _ when game.moves.length >= 2 * maxBotMoves => EndReason.tooLong,
  _ => null,
};

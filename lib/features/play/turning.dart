import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// What turns to the player whose move it is, when two people share a device.
///
/// Turning both would show the pieces as if nothing had turned, so it is one choice.
enum Turning {
  nothing,

  /// For a device that goes from hand to hand.
  board,

  /// For a device that lies between the two.
  pieces;

  String inWords(AppLocalizations l10n) => switch (this) {
    nothing => l10n.turnNothing,
    board => l10n.turnBoard,
    pieces => l10n.turnPieces,
  };

  String explanation(AppLocalizations l10n) => switch (this) {
    nothing => l10n.explainTurnNothing,
    board => l10n.explainTurnBoard,
    pieces => l10n.explainTurnPieces,
  };
}

final turningProvider = SettingProvider<Turning>(
  () => Setting(
    PreferenceKey.playTurning,
    choices: Turning.values.asNameMap(),
    fallback: Turning.nothing,
  ),
);

extension TurnOfBoard on PlayState {
  /// To whom the board or the pieces turn: to the side that has to move, also while somebody looks at an
  /// earlier position. After the move that ends the game nobody has to, so nothing turns any more.
  Side get facing {
    final turn = line.position.turn;
    return line.status is GameOver ? turn.opposite : turn;
  }
}

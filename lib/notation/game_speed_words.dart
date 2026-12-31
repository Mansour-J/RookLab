import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/l10n/app_localizations.dart';

extension GameSpeedWords on GameSpeed {
  String label(AppLocalizations l10n) => switch (this) {
    GameSpeed.bullet => l10n.bullet,
    GameSpeed.blitz => l10n.blitz,
    GameSpeed.rapid => l10n.rapid,
    GameSpeed.classical => l10n.classical,
    GameSpeed.correspondence => l10n.correspondence,
  };
}

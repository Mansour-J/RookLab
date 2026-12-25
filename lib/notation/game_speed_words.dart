import 'package:material_ui/material_ui.dart';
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

  IconData get icon => switch (this) {
    GameSpeed.bullet => Icons.rocket_launch_outlined,
    GameSpeed.blitz => Icons.bolt,
    GameSpeed.rapid => Icons.timer_outlined,
    GameSpeed.classical => Icons.hourglass_empty,
    GameSpeed.correspondence => Icons.mail_outline,
  };
}

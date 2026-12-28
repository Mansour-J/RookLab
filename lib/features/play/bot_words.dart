import 'package:material_ui/material_ui.dart';
import 'package:rooklab/bots/bot.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// How a bot is presented.
extension BotWords on Bot {
  IconData get icon => switch (this) {
    Character.comet => Icons.rocket_launch_outlined,
    Character.magnet => Icons.savings_outlined,
    Character.spark => Icons.bolt,
    Character.granite => Icons.landscape_outlined,
    Character.clamp => Icons.compress,
    Character.frost => Icons.ac_unit,
    Character.mirage => Icons.blur_on,
    Character.echo => Icons.flip,
    Classic.turochamp => Icons.history_edu,
    Classic.bernstein => Icons.dns_outlined,
    Classic.sargon => Icons.save_outlined,
  };

  Accent get accent => switch (this) {
    Character.comet || Character.spark => Accent.brick,
    Character.magnet || Character.echo => Accent.plum,
    Character.granite || Character.clamp => Accent.green,
    Character.frost || Character.mirage => Accent.blue,
    Classic() => Accent.amber,
  };

  String about(AppLocalizations l10n) => switch (this) {
    Character.comet => l10n.aboutComet,
    Character.magnet => l10n.aboutMagnet,
    Character.spark => l10n.aboutSpark,
    Character.granite => l10n.aboutGranite,
    Character.clamp => l10n.aboutClamp,
    Character.frost => l10n.aboutFrost,
    Character.mirage => l10n.aboutMirage,
    Character.echo => l10n.aboutEcho,
    Classic.turochamp => l10n.aboutTurochamp,
    Classic.bernstein => l10n.aboutBernstein,
    Classic.sargon => l10n.aboutSargon,
  };
}

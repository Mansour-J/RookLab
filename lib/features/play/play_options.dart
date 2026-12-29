import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help_switches.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// What the app does during a game. The setup of a game leads here, and so do the settings.
class PlayOptions extends StatelessWidget {
  const PlayOptions({super.key});

  static const path = '/play/options';

  static const _maxContentWidth = 560.0;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(AppLocalizations.of(context).whilePlaying)),
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => ListView(
          padding: EdgeInsets.symmetric(
            horizontal: math.max(0, (constraints.maxWidth - _maxContentWidth) / 2),
            vertical: 8,
          ),
          children: const [HelpSwitches(), GameSwitches()],
        ),
      ),
    ),
  );
}

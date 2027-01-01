import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/play/game_switches.dart';
import 'package:rooklab/features/play/help_switches.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// What the app does during a game. The setup of a game leads here, and so do the settings.
class PlayOptions extends StatelessWidget {
  const PlayOptions({super.key, this.hasBack = true});

  static const path = '/play/options';

  /// Whether it is a page of its own, and not beside a list that leads to it.
  final bool hasBack;

  @override
  Widget build(BuildContext context) => PageFrame(
    width: PageWidth.choices,
    leading: hasBack ? const BackButton() : null,
    title: Text(AppLocalizations.of(context).whilePlaying),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: const [_MarksLink(), HelpSwitches(), GameSwitches()],
      ),
    ),
  );
}

/// For every game, and so above what is only for some.
class _MarksLink extends StatelessWidget {
  const _MarksLink();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      // So that it stands out from the switches below it. The board has the same icon for this.
      leading: const AccentIcon(Icons.tips_and_updates_outlined, accent: Accent.amber),
      title: Text(l10n.marks),
      subtitle: Text(l10n.explainMarks),
      trailing: const Icon(Icons.chevron_right),
      // This page is in two places, and so is that one.
      onTap: () => context.go('${GoRouterState.of(context).uri.path}/marks'),
    );
  }
}

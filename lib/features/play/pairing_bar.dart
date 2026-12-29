import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/features/play/pairing.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The choice of who plays whom, at the top of each page on which a game is set up.
class PairingBar extends ConsumerWidget {
  /// Another choice leads to another page. With this key the bar goes along, and keeps the focus of the
  /// keyboard.
  const PairingBar() : super(key: const GlobalObjectKey(PairingBar));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: ChoiceBar<Pairing>(
        choices: [
          (value: Pairing.computer, label: l10n.playComputer, icon: Icons.person_outline),
          (value: Pairing.people, label: l10n.twoPlayers, icon: Icons.people_outline),
          (value: Pairing.bots, label: l10n.twoBots, icon: Icons.smart_toy_outlined),
        ],
        selected: ref.watch(pairingProvider),
        onSelected: (pairing) => unawaited(ref.read(pairingProvider.notifier).select(pairing)),
      ),
    );
  }
}

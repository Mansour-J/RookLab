import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

SettingProvider<bool> _switch(PreferenceKey key, {required bool isOnAtFirst}) => SettingProvider(
  () => Setting(key, choices: const {'on': true, 'off': false}, fallback: isOnAtFirst),
);

/// Whether the user can choose their next move while the opponent thinks.
final premovesProvider = _switch(PreferenceKey.playPremoves, isOnAtFirst: false);

/// Whether opponents resign when all is lost.
final botsResignProvider = _switch(PreferenceKey.playResigns, isOnAtFirst: false);

/// Whether opponents offer a draw when nobody seems to get anywhere.
final botsOfferDrawsProvider = _switch(PreferenceKey.playDrawOffers, isOnAtFirst: true);

/// Whether there is a question before a game goes on from an earlier position, because it loses moves.
final asksToPlayOnProvider = _switch(PreferenceKey.playAsksToPlayOn, isOnAtFirst: true);

/// What can happen in a game against the computer.
class GameSwitches extends ConsumerWidget {
  const GameSwitches({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        for (final (setting, title, explanation) in [
          (premovesProvider, l10n.premoves, l10n.explainPremoves),
          (botsResignProvider, l10n.botsResign, l10n.explainBotsResign),
          (botsOfferDrawsProvider, l10n.botsOfferDraws, l10n.explainBotsOfferDraws),
          (asksToPlayOnProvider, l10n.asksToPlayOn, l10n.explainAsksToPlayOn),
        ])
          SwitchTile(
            title: Text(title),
            subtitle: Text(explanation),
            value: ref.watch(setting),
            onChanged: (isOn) => unawaited(ref.read(setting.notifier).select(isOn)),
          ),
      ],
    );
  }
}

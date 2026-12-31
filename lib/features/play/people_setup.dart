import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/side_tile.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/features/play/clock_picker.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/play/player_names.dart';
import 'package:rooklab/features/play/setup_page.dart';
import 'package:rooklab/features/play/turning.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Lets two people who share this device say who they are, and how they want to play.
class PeopleSetup extends ConsumerWidget {
  const PeopleSetup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final turning = ref.watch(turningProvider);
    Person player(Side side) => personCalled(ref.read(playerNameProviders[side]!));
    return SetupPage(
      startLabel: l10n.playAsTwo,
      onStart: () => startBetween(
        ref,
        GameSetup.between(
          white: player(Side.white),
          black: player(Side.black),
          timeControl: ref.read(timeControlProvider),
        ),
        userName: l10n.you,
        canBeChess960: true,
      ),
      children: [
        SetupSection(title: l10n.names, children: const [_Names()]),
        if (ref.watch(playStartProvider) == null) const StartKindSection(),
        SetupSection(
          title: l10n.clock,
          explanation: l10n.explainClock,
          children: const [ClockPicker()],
        ),
        SetupSection(
          title: l10n.whatTurns,
          children: [
            ChoiceBar<Turning>(
              choices: [
                for (final turning in Turning.values)
                  (value: turning, label: turning.inWords(l10n), icon: null),
              ],
              selected: turning,
              onSelected: (turning) =>
                  unawaited(ref.read(turningProvider.notifier).select(turning)),
            ),
            const SizedBox(height: 8),
            FaintText(turning.explanation(l10n)),
          ],
        ),
      ],
    );
  }
}

class _Names extends ConsumerWidget {
  const _Names();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void swap() {
      final [white, black] = [for (final side in Side.values) ref.read(playerNameProviders[side]!)];
      unawaited(ref.read(playerNameProviders[Side.white]!.notifier).select(black));
      unawaited(ref.read(playerNameProviders[Side.black]!.notifier).select(white));
    }

    return Row(
      children: [
        const Expanded(
          child: Column(
            children: [
              // Room for what each field is called, which is on its upper edge.
              SizedBox(height: 8),
              _NameField(Side.white),
              SizedBox(height: 16),
              _NameField(Side.black),
            ],
          ),
        ),
        const SizedBox(width: 4),
        IconButton(
          onPressed: swap,
          tooltip: AppLocalizations.of(context).swapNames,
          icon: const Icon(Icons.swap_vert),
        ),
      ],
    );
  }
}

class _NameField extends ConsumerStatefulWidget {
  const _NameField(this.side);

  final Side side;

  @override
  ConsumerState<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends ConsumerState<_NameField> {
  /// More than that has no room anywhere.
  static const _maxLength = 40;

  late final _setting = playerNameProviders[widget.side]!;
  late final _text = TextEditingController(text: ref.read(_setting));

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // The names can change places.
    ref.listen(_setting, (_, name) {
      if (name != _text.text) _text.text = name;
    });
    return Row(
      children: [
        SideTile(side: widget.side),
        const SizedBox(width: 12),
        Expanded(
          child: TextField(
            controller: _text,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.words,
            textInputAction: widget.side == Side.white
                ? TextInputAction.next
                : TextInputAction.done,
            inputFormatters: [LengthLimitingTextInputFormatter(_maxLength)],
            onChanged: (name) => unawaited(ref.read(_setting.notifier).select(name)),
            decoration: InputDecoration(labelText: widget.side.inWords(l10n)),
          ),
        ),
      ],
    );
  }
}

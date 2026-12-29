import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A choice between the usual clocks, and any other.
class ClockPicker extends ConsumerWidget {
  const ClockPicker({super.key});

  static const _usual = [
    null,
    TimeControl(1, 0),
    TimeControl(3, 2),
    TimeControl(5, 0),
    TimeControl(10, 0),
    TimeControl(15, 10),
    TimeControl(30, 0),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final selected = ref.watch(timeControlProvider);
    final other = _usual.contains(selected) ? null : selected;

    void select(TimeControl? control) {
      unawaited(ref.read(timeControlProvider.notifier).select(control));
      SelectionFeedback.give(context);
    }

    Future<void> ask() async {
      final control = await showDialog<TimeControl>(
        context: context,
        builder: (context) => _ClockDialog(selected ?? const TimeControl(10, 0)),
      );
      if (control != null && context.mounted) select(control);
    }

    Widget nameOf(TimeControl control) => Text(
      control.name,
      semanticsLabel: l10n.spokenTimeControl(control.minutes, control.increment),
    );
    return Wrap(
      spacing: 8,
      // For fingers, the chips have room around them already.
      runSpacing: context.hasMouse ? 8 : 0,
      children: [
        for (final control in _usual)
          ChoiceChip(
            showCheckmark: false,
            label: control == null ? Text(l10n.noClock) : nameOf(control),
            selected: control == selected,
            onSelected: (_) => select(control),
          ),
        ChoiceChip(
          showCheckmark: false,
          avatar: const Icon(Icons.tune),
          label: other == null ? Text(l10n.otherClock) : nameOf(other),
          selected: other != null,
          onSelected: (_) => unawaited(ask()),
        ),
      ],
    );
  }
}

/// Asks for a clock. Closes with null if the user does not want another one after all.
class _ClockDialog extends StatefulWidget {
  const _ClockDialog(this.initial);

  final TimeControl initial;

  @override
  State<_ClockDialog> createState() => _ClockDialogState();
}

class _ClockDialogState extends State<_ClockDialog> {
  late int _minutes = widget.initial.minutes;
  late int _increment = widget.initial.increment;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(l10n.otherClock),
      scrollable: true,
      content: SizedBox(
        width: 400,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Amount(
              value: _minutes,
              least: TimeControl.leastMinutes,
              most: TimeControl.mostMinutes,
              labelOf: l10n.clockMinutes,
              less: l10n.minuteLess,
              more: l10n.minuteMore,
              onChanged: (minutes) => setState(() => _minutes = minutes),
            ),
            const SizedBox(height: 16),
            _Amount(
              value: _increment,
              least: 0,
              most: TimeControl.mostIncrement,
              labelOf: l10n.clockIncrement,
              less: l10n.secondLess,
              more: l10n.secondMore,
              onChanged: (increment) => setState(() => _increment = increment),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(
          onPressed: () => Navigator.pop(context, TimeControl(_minutes, _increment)),
          child: Text(l10n.useClock),
        ),
      ],
    );
  }
}

/// A slider to get close to a number, and a button on each side of it to get there: with a finger, one of so
/// many cannot be hit.
class _Amount extends StatelessWidget {
  const _Amount({
    required this.value,
    required this.least,
    required this.most,
    required this.labelOf,
    required this.less,
    required this.more,
    required this.onChanged,
  });

  final int value;
  final int least;
  final int most;
  final String Function(int value) labelOf;
  final String less;
  final String more;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      // The slider says the same to a screen reader.
      ExcludeSemantics(child: Text(labelOf(value), style: Theme.of(context).textTheme.titleMedium)),
      Row(
        children: [
          IconButton(
            onPressed: value > least ? () => onChanged(value - 1) : null,
            tooltip: less,
            icon: const Icon(Icons.remove),
          ),
          Expanded(
            child: Slider(
              value: value.toDouble(),
              min: least.toDouble(),
              max: most.toDouble(),
              divisions: most - least,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
              semanticFormatterCallback: (value) => labelOf(value.round()),
              onChanged: (value) => onChanged(value.round()),
            ),
          ),
          IconButton(
            onPressed: value < most ? () => onChanged(value + 1) : null,
            tooltip: more,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
    ],
  );
}

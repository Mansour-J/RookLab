import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/features/studies/study_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/study_cards.dart';

/// Lets the user choose what is asked about a study.
class CardChoice extends StatelessWidget {
  const CardChoice({super.key, required this.cards, required this.goal, required this.onChanged});

  final CardKind? cards;
  final StudyGoal goal;
  final void Function(CardKind? cards, StudyGoal goal) onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return RadioGroup<CardKind?>(
      groupValue: cards,
      onChanged: (cards) => onChanged(cards, goal),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RadioListTile<CardKind?>(value: null, title: Text(l10n.studyCardsNone)),
          for (final kind in CardKind.values)
            RadioListTile<CardKind?>(
              value: kind,
              title: Text(kind.title(l10n)),
              subtitle: Text(kind.help(l10n)),
            ),
          if (cards == CardKind.goal)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  ChoiceBar<GoalAim>(
                    choices: [
                      for (final aim in GoalAim.values)
                        (value: aim, label: aim.title(l10n), icon: null),
                    ],
                    selected: goal.aim,
                    onSelected: (aim) => onChanged(cards, StudyGoal(aim, moves: goal.moves)),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      for (final moves in StudyGoal.moveChoices)
                        ChoiceChip(
                          label: Text(l10n.studyGoalMoves(moves)),
                          selected: moves == goal.moves,
                          onSelected: (_) => onChanged(cards, StudyGoal(goal.aim, moves: moves)),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Which side the user studies.
class SideChoice extends StatelessWidget {
  const SideChoice({super.key, required this.side, required this.onSelected});

  final Side side;
  final ValueChanged<Side> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ChoiceBar<Side>(
      choices: [
        (value: Side.white, label: l10n.asWhite, icon: null),
        (value: Side.black, label: l10n.asBlack, icon: null),
      ],
      selected: side,
      onSelected: onSelected,
    );
  }
}

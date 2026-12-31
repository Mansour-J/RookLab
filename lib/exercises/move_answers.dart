import 'package:material_ui/material_ui.dart';
import 'package:rooklab/exercises/explanation_words.dart';

/// The questions that a player asks about a move, each with its answer below it.
class MoveAnswers extends StatelessWidget {
  const MoveAnswers(this.questions, {super.key, required this.spoken, this.isDense = false});

  final List<MoveQuestion> questions;

  /// The same with the moves in words, to listen to.
  final List<MoveQuestion> spoken;

  /// Whether there is something else to read, so that these should not take much room.
  final bool isDense;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, (:question, :answer)) in questions.indexed)
          MergeSemantics(
            child: Padding(
              padding: EdgeInsets.only(bottom: isDense ? 8 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    question,
                    style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
                  ),
                  if (!isDense) const SizedBox(height: 2),
                  Text(
                    answer,
                    semanticsLabel: spoken[index].answer,
                    style: isDense ? theme.textTheme.bodyMedium : theme.textTheme.bodyLarge,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/studies/study_files.dart';
import 'package:rooklab/features/studies/study_menu.dart';
import 'package:rooklab/features/studies/study_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/training/study_training.dart';
import 'package:rooklab/training/training.dart';

/// A study in a list: how it looks, what it is called, and whether there is something to do.
class StudyTile extends ConsumerWidget {
  const StudyTile(this.study, {super.key, required this.isSelected, required this.onSelect});

  final Study study;

  /// Null while the user does not choose any.
  final bool? isSelected;

  final VoidCallback onSelect;

  static const _boardSize = 72.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final cards = ref.watch(studyCardsProvider.select((all) => all.of(study.id)));
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final status = statusOf(cards, today, l10n);
    final isChoosing = isSelected != null;
    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: Semantics(
              button: true,
              selected: isSelected,
              child: Material(
                color: (isSelected ?? false) ? theme.colorScheme.secondaryContainer : null,
                type: (isSelected ?? false) ? MaterialType.canvas : MaterialType.transparency,
                borderRadius: AppTheme.cardRadius,
                child: InkWell(
                  borderRadius: AppTheme.cardRadius,
                  onTap: isChoosing ? onSelect : () => ref.read(openStudyProvider)(study.id),
                  onLongPress: onSelect,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
                    child: Row(
                      children: [
                        MiniBoard(
                          fen: faceOf(study).fen,
                          size: _boardSize,
                          orientation: study.side,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                study.name,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium,
                              ),
                              if (status != null) Text(status, style: theme.textTheme.bodyMedium),
                              if (study.tags.isNotEmpty)
                                Text(
                                  study.tags.join(', '),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: faint,
                                ),
                            ],
                          ),
                        ),
                        if (isChoosing)
                          ExcludeSemantics(
                            child: Checkbox(value: isSelected, onChanged: (_) => onSelect()),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (!isChoosing)
          StudyMenu(
            icon: Icons.more_vert,
            label: '${l10n.moreActions}: ${study.name}',
            items: [
              (
                icon: Icons.tune,
                label: l10n.studyOptions,
                onPressed: () => context.go(studyLocation(study.id)),
              ),
              if (cards.isNotEmpty)
                (
                  icon: Icons.school_outlined,
                  label: l10n.studyTrain,
                  onPressed: () => context.go(trainLocation(studies: [study.id])),
                ),
              (
                icon: Icons.print_outlined,
                label: l10n.sheetMake,
                onPressed: () => printStudies(ref, [study]),
              ),
            ],
          ),
      ],
    );
  }
}

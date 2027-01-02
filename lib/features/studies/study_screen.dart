import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/studies/card_choice.dart';
import 'package:rooklab/features/studies/folder_picker.dart';
import 'package:rooklab/features/studies/study_files.dart';
import 'package:rooklab/features/studies/study_games.dart';
import 'package:rooklab/features/studies/study_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/studies/study_cards.dart';
import 'package:rooklab/training/spaced_repetition.dart' show SpacedStage;
import 'package:rooklab/training/study_training.dart';
import 'package:rooklab/training/training.dart';

/// Everything about a study besides its moves: what it is called, where it is, and what is learned with it.
class StudyScreen extends ConsumerStatefulWidget {
  const StudyScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends ConsumerState<StudyScreen> {
  final _name = TextEditingController();
  final _tags = TextEditingController();

  @override
  void initState() {
    super.initState();
    // While somebody writes, the fields are ahead of the study. So they only look at it once.
    if (ref.read(studiesProvider.notifier).find(widget.id) case final study?) {
      _name.text = study.name;
      _tags.text = study.tags.join(', ');
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _tags.dispose();
    super.dispose();
  }

  void _change(Study Function(Study study) change) =>
      ref.read(studiesProvider.notifier).change(widget.id, change);

  Future<void> _move(Study study) async {
    final chosen = await showFolderPicker(context, current: study.folder);
    if (chosen != null) _change((study) => study.copyWith(folder: () => chosen.id));
  }

  void _delete(Study study) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(studiesProvider.notifier).delete(study.id);
    showWithUndo(context, l10n.studiesDeleted(1), label: l10n.undo, onUndo: restore);
    context.go(folderLocation(study.folder));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final study = ref.watch(studyProvider(widget.id));
    final tree = ref.watch(foldersProvider);
    final folder = study == null ? null : tree[study.folder];
    final leading = IconButton(
      onPressed: () => context.go(folderLocation(folder?.id)),
      tooltip: folder == null ? l10n.studyBack : l10n.studyBackToFolder(folder.name),
      icon: const Icon(Icons.arrow_back),
    );
    if (study == null) {
      return PageFrame(
        width: PageWidth.choices,
        leading: leading,
        title: Text(l10n.studies),
        body: Center(child: Text(l10n.studyGone)),
      );
    }
    final cards = ref.watch(studyCardsProvider.select((all) => all.of(study.id)));
    Widget heading(String text) => Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Semantics(header: true, child: Text(text, style: theme.textTheme.titleMedium)),
    );
    return PageFrame(
      width: PageWidth.choices,
      leading: leading,
      title: Text(study.name),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Row(
            children: [
              MiniBoard(fen: faceOf(study).fen, size: 128, orientation: study.side),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => ref.read(openStudyProvider)(study.id),
                      icon: const Icon(Icons.grid_on_outlined),
                      label: Text(l10n.openOnBoard),
                    ),
                    if (cards.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => context.go(trainLocation(studies: [study.id])),
                        icon: const Icon(Icons.school_outlined),
                        label: Text(l10n.studyTrain),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...<Widget>[
            TextField(
              controller: _name,
              decoration: InputDecoration(labelText: l10n.studyName),
              onChanged: (name) {
                if (name.trim().isNotEmpty) _change((it) => it.copyWith(name: name.trim()));
              },
            ),
            TextField(
              controller: _tags,
              decoration: InputDecoration(
                labelText: l10n.studyTags,
                helperText: l10n.studyTagsHelp,
              ),
              onChanged: (tags) => _change((it) => it.copyWith(tags: readTags(tags))),
            ),
            OutlinedButton.icon(
              onPressed: () => unawaited(_move(study)),
              icon: const Icon(Icons.folder_outlined),
              label: Text(folder?.name ?? l10n.studyNoFolder),
            ),
            heading(l10n.studySide),
            SideChoice(
              side: study.side,
              onSelected: (side) => _change((it) => it.copyWith(side: side)),
            ),
            heading(l10n.studyCardsTitle),
          ].expand((it) => [it, const SizedBox(height: 12)]),
          CardChoice(
            cards: study.cards,
            goal: study.goal,
            onChanged: (cards, goal) =>
                _change((it) => it.copyWith(cards: () => cards, goal: goal)),
          ),
          if (study.cards != null) ...[
            heading(l10n.studyProgress),
            const SizedBox(height: 8),
            _Progress(study, cards),
          ],
          if (study.cards == CardKind.opening) ...[
            heading(l10n.studyGames),
            const SizedBox(height: 4),
            StudyGames(study),
          ],
          const SizedBox(height: 24),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => unawaited(saveStudies(context, ref, [study])),
                icon: const Icon(Icons.save_alt),
                label: Text(l10n.saveGame),
              ),
              OutlinedButton.icon(
                onPressed: () => printStudies(ref, [study]),
                icon: const Icon(Icons.print_outlined),
                label: Text(l10n.studyPrint),
              ),
              OutlinedButton.icon(
                onPressed: () => _delete(study),
                icon: const Icon(Icons.delete_outline),
                label: Text(l10n.studyDelete),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// How many cards there are at each stage, and a way to begin again.
class _Progress extends ConsumerWidget {
  const _Progress(this.study, this.cards);

  final Study study;
  final List<StudyCard> cards;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    if (cards.isEmpty) return Text(l10n.studyNoCards);
    final today = ref.watch(trainingProvider.select((state) => state.today));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(statusOf(cards, today, l10n)!),
        const SizedBox(height: 4),
        for (final (stage, label) in [
          (SpacedStage.fresh, l10n.stageFresh),
          (SpacedStage.learning, l10n.stageLearning),
          (SpacedStage.known, l10n.stageKnown),
          (SpacedStage.mastered, l10n.stageMastered),
        ])
          if (cards.where((it) => it.stage == stage).length case final count when count > 0)
            MergeSemantics(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Expanded(child: Text(label)),
                    Text('$count'),
                  ],
                ),
              ),
            ),
        if (cards.any((it) => !it.isNew))
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () {
                ref.read(studyCardsProvider.notifier).restart(study.id);
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(content: Text(l10n.studyRestarted)));
              },
              icon: const Icon(Icons.replay),
              label: Text(l10n.studyRestart),
            ),
          ),
      ],
    );
  }
}

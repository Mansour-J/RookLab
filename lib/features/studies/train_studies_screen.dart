import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/exercises/exercise_progress.dart';
import 'package:rooklab/exercises/study_exercise.dart';
import 'package:rooklab/features/studies/studies_screen.dart';
import 'package:rooklab/features/studies/study_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/training/due.dart' show maxAtOnce;
import 'package:rooklab/training/study_training.dart';
import 'package:rooklab/training/training.dart';

/// Trains these [studies], or a [folder] with all below it, or everything: first what is due, and then what is new.
class TrainStudiesScreen extends ConsumerStatefulWidget {
  const TrainStudiesScreen({super.key, this.studies, this.folder});

  final List<String>? studies;
  final String? folder;

  @override
  ConsumerState<TrainStudiesScreen> createState() => _TrainStudiesScreenState();
}

class _TrainStudiesScreenState extends ConsumerState<TrainStudiesScreen> {
  /// What there is to do. The list does not change while the user works on it.
  late List<StudyCard> _cards;
  int _index = 0;

  /// How it went with those that are done.
  final _results = <bool>[];

  @override
  void initState() {
    super.initState();
    _begin();
  }

  void _begin() {
    final all = ref.read(studyCardsProvider);
    _cards = all
        .trainingOf({for (final card in _allCards) card.study.id}, ref.read(trainingProvider).today)
        .take(maxAtOnce)
        .toList();
    _index = 0;
    _results.clear();
  }

  /// Everything that could be asked.
  List<StudyCard> get _allCards {
    final all = ref.read(studyCardsProvider);
    return switch (widget.studies) {
      final studies? => [for (final study in studies) ...all.of(study)],
      null => cardsIn(all, ref.read(foldersProvider), widget.folder),
    };
  }

  /// The only study that this is about.
  Study? get _only => switch (widget.studies) {
    [final study] => ref.read(studiesProvider.notifier).find(study),
    _ => null,
  };

  void _close() => context.go(switch (_only) {
    final study? => studyLocation(study.id),
    null => folderLocation(widget.folder),
  });

  /// How many more there are today.
  int get _more {
    final today = ref.read(trainingProvider).today;
    final count = _allCards.where((it) => it.isNew || it.isDueOn(today)).length;
    return count > maxAtOnce ? maxAtOnce : count;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_index < _cards.length) {
      return StudyExercise(
        _cards[_index],
        key: ValueKey(_index),
        progress: ExerciseProgress(
          title: l10n.inThisTraining,
          number: _index + 1,
          count: _cards.length,
          results: [..._results],
        ),
        onFinished: (outcome) => setState(() => _results.add(outcome.isSolved)),
        nextLabel: _index == _cards.length - 1 ? l10n.finish : l10n.nextOne,
        onNext: () => setState(() => _index++),
        onClose: _close,
      );
    }
    final theme = Theme.of(context);
    final more = _more;
    final title = _only?.name ?? ref.read(foldersProvider)[widget.folder]?.name;
    return PageFrame(
      width: PageWidth.text,
      leading: IconButton(
        onPressed: _close,
        tooltip: l10n.back,
        icon: const Icon(Icons.arrow_back),
      ),
      title: Text(title ?? l10n.studies),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Icon(Icons.check_circle_outline, size: 48, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Semantics(
                liveRegion: true,
                child: Text(
                  _results.isEmpty ? l10n.studyNoCards : l10n.studyTrainingDone,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge,
                ),
              ),
              if (_results.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  l10n.knownToday(_results.where((it) => it).length, _results.length),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 24),
              if (more > 0 && _results.isNotEmpty) ...[
                FilledButton(onPressed: () => setState(_begin), child: Text(l10n.goOnWith(more))),
                const SizedBox(height: 8),
                TextButton(onPressed: _close, child: Text(l10n.enoughForToday)),
              ] else
                FilledButton(onPressed: _close, child: Text(l10n.finish)),
            ],
          ),
        ),
      ),
    );
  }
}

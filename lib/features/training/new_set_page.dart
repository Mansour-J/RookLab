import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/exercises/puzzle_collections.dart';
import 'package:rooklab/features/training/puzzle_screen.dart' show puzzleRandomProvider;
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/training.dart';

/// How many puzzles of a collection fit.
final _countProvider = FutureProvider.autoDispose
    .family<int, ({Download? collection, PuzzleChoice choice})>((ref, asked) {
      final choice = asked.choice;
      return ref
          .watch(puzzlesOfProvider(asked.collection))
          .count(lowest: choice.lowest, highest: choice.highest, themes: choice.themes);
    });

/// What the user wants a new set to be.
typedef NewSet = ({
  String name,
  PuzzleSource source,
  PuzzleChoice choice,
  int count,
  math.Random random,
});

/// Asks what a new set of puzzles is made of.
class NewSetPage extends ConsumerStatefulWidget {
  const NewSetPage({
    super.key,
    required this.names,
    required this.sizeHint,
    required this.plan,
    required this.onBack,
    required this.create,
    required this.onCreated,
  });

  /// Those of the sets that are there.
  final Set<String> names;

  /// What to think of when choosing how many puzzles there are.
  final String sizeHint;

  /// Asks how the set is trained.
  final Widget plan;

  final VoidCallback onBack;

  /// Returns the identifier of the set, or null if there were no puzzles.
  final Future<String?> Function(NewSet set) create;

  final ValueChanged<String> onCreated;

  @override
  ConsumerState<NewSetPage> createState() => _NewSetPageState();
}

class _NewSetPageState extends ConsumerState<NewSetPage> {
  final _name = TextEditingController();

  /// Kept while the user looks at mixed puzzles.
  final _themes = <PuzzleTheme>{};
  bool _isMixed = true;

  late RangeValues _range = () {
    final rating = (ref.read(trainingProvider).puzzleRating / _step).round() * _step;
    return RangeValues(
      (rating - 200).clamp(_lowest, _highest - 200).toDouble(),
      (rating + 200).clamp(_lowest + 200, _highest).toDouble(),
    );
  }();

  /// Counts as soon as it is on the device.
  late Download? _chosen = ref.read(usedCollectionProvider);

  int _size = 100;

  /// Stays in sight while the next one is being found out.
  int? _count;

  bool _isCreating = false;

  /// At its ends, the slider also takes in everything beyond.
  static const _lowest = 400;
  static const _highest = 2800;
  static const _step = 100;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  PuzzleChoice get _choice => PuzzleChoice(
    themes: _isMixed ? const {} : {..._themes},
    lowest: _range.start <= _lowest ? 0 : _range.start.round(),
    highest: _range.end >= _highest ? 4000 : _range.end.round(),
  );

  /// Whether the user wants to choose themes, but has not yet.
  bool get _hasNoTheme => !_isMixed && _themes.isEmpty;

  Download? _collection() => switch (_chosen) {
    final chosen? when ref.watch(isReadyProvider(chosen)) => chosen,
    _ => null,
  };

  /// Says what is in it, and is different from the names of the other sets.
  String _usualName(AppLocalizations l10n) {
    final themes = _choice.themes;
    final name = themes.isEmpty ? l10n.mixedPuzzles : themes.inWords(l10n);
    final others = widget.names;
    return [
      name,
      for (var number = 2; number <= others.length + 1; number++) '$name $number',
    ].firstWhere((it) => !others.contains(it));
  }

  Future<void> _create(Download? collection, String usualName) async {
    final messages = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    setState(() => _isCreating = true);
    final name = _name.text.trim();
    String? id;
    try {
      id = await widget.create((
        name: name.isEmpty ? usualName : name,
        source: ref.read(puzzlesOfProvider(collection)),
        choice: _choice,
        count: _size,
        random: ref.read(puzzleRandomProvider),
      ));
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while making a set of puzzles');
    }
    if (!mounted) return;
    if (id != null) return widget.onCreated(id);
    setState(() => _isCreating = false);
    messages
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.setNotCreated)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collection = _collection();
    final count = _count = _hasNoTheme
        ? 0
        : ref.watch(_countProvider((collection: collection, choice: _choice))).value ?? _count;
    final usualName = _usualName(l10n);
    return TrainingPage(
      title: l10n.createSet,
      width: PageWidth.choices,
      onBack: widget.onBack,
      backLabel: l10n.backToSets,
      bottom: _Create(
        text: switch (count) {
          _ when _hasNoTheme => l10n.chooseSomeTheme,
          null => '',
          > 0 when count < _size => l10n.fewerPuzzles(count),
          _ => l10n.puzzlesToChooseFrom(count),
        },
        onCreate: _isCreating || (count ?? 0) == 0
            ? null
            : () => unawaited(_create(collection, usualName)),
      ),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          SettingTitle(l10n.setThemeTitle),
          ChoiceBar(
            choices: [
              (value: true, label: l10n.mixedThemes, icon: null),
              (value: false, label: l10n.someThemes, icon: null),
            ],
            selected: _isMixed,
            onSelected: (isMixed) => setState(() => _isMixed = isMixed),
          ),
          if (!_isMixed) ...[
            const SizedBox(height: 12),
            Text(
              l10n.aboutSomeThemes,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                for (final theme in PuzzleTheme.values)
                  FilterChip(
                    label: Text(theme.label(l10n)),
                    selected: _themes.contains(theme),
                    onSelected: (isChosen) {
                      setState(() => isChosen ? _themes.add(theme) : _themes.remove(theme));
                      SelectionFeedback.give(context);
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 28),
          _Difficulty(
            range: _range,
            choice: _choice,
            onChanged: (range) => setState(() => _range = range),
          ),
          const SizedBox(height: 20),
          SettingTitle(l10n.setSizeTitle, explanation: widget.sizeHint),
          ChoiceBar(
            choices: [for (final size in setSizes) (value: size, label: '$size', icon: null)],
            selected: _size,
            onSelected: (size) => setState(() => _size = size),
          ),
          const SizedBox(height: 28),
          SettingTitle(l10n.chooseCollection),
          PuzzleCollections(
            selected: collection,
            onSelected: (collection) => setState(() => _chosen = collection),
          ),
          const SizedBox(height: 28),
          TextField(
            controller: _name,
            decoration: InputDecoration(
              labelText: l10n.setName,
              hintText: usualName,
              floatingLabelBehavior: FloatingLabelBehavior.always,
            ),
          ),
          const SizedBox(height: 32),
          Semantics(
            header: true,
            child: Text(l10n.setPlanTitle, style: Theme.of(context).textTheme.titleLarge),
          ),
          const SizedBox(height: 12),
          widget.plan,
        ],
      ),
    );
  }
}

/// Between which ratings the puzzles are.
class _Difficulty extends ConsumerWidget {
  const _Difficulty({required this.range, required this.choice, required this.onChanged});

  final RangeValues range;
  final PuzzleChoice choice;
  final ValueChanged<RangeValues> onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isOpenBelow = choice.lowest == 0;
    final isOpenAbove = choice.highest > _NewSetPageState._highest;
    final rating = ref.watch(trainingProvider.select((state) => state.puzzleRating));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingTitle(
          l10n.setDifficultyTitle,
          value: l10n.setDifficulty(
            switch ((isOpenBelow, isOpenAbove)) {
              (true, true) => 'all',
              (true, false) => 'upTo',
              (false, true) => 'from',
              _ => 'between',
            },
            choice.lowest,
            choice.highest,
          ),
          explanation: l10n.yourRatingIs(rating),
        ),
        RangeSlider(
          values: range,
          min: _NewSetPageState._lowest.toDouble(),
          max: _NewSetPageState._highest.toDouble(),
          divisions:
              (_NewSetPageState._highest - _NewSetPageState._lowest) ~/ _NewSetPageState._step,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          semanticFormatterCallback: (value) => '${value.round()}',
          onChanged: (range) {
            // Room for some puzzles stays between them.
            final end = math.max(range.end, _NewSetPageState._lowest + 100.0);
            onChanged(RangeValues(math.min(range.start, end - 100), end));
          },
        ),
      ],
    );
  }
}

/// How many puzzles there are for this, and the button, at the bottom of the page.
class _Create extends StatelessWidget {
  const _Create({required this.text, required this.onCreate});

  final String text;
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: OverflowBar(
          alignment: MainAxisAlignment.end,
          overflowAlignment: OverflowBarAlignment.end,
          spacing: 16,
          overflowSpacing: 8,
          children: [
            Semantics(liveRegion: true, child: Text(text)),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.add),
              label: Text(l10n.createSet),
            ),
          ],
        ),
      ),
    );
  }
}

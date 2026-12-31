import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/folding_line.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/setting_title.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/woodpecker_icon.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/exercises/puzzle_collections.dart';
import 'package:rooklab/features/training/puzzle_screen.dart' show puzzleRandomProvider;
import 'package:rooklab/features/training/set_parts.dart';
import 'package:rooklab/features/training/set_words.dart';
import 'package:rooklab/features/training/spaced_plan.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/theme_chips.dart';
import 'package:rooklab/features/training/training_page.dart';
import 'package:rooklab/features/training/training_words.dart';
import 'package:rooklab/features/training/woodpecker_plan.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/report_storage_error.dart';
import 'package:rooklab/storage/spaced_table.dart';
import 'package:rooklab/storage/woodpecker_table.dart';
import 'package:rooklab/training/memory.dart';
import 'package:rooklab/training/puzzle_sets.dart';
import 'package:rooklab/training/puzzle_source.dart';
import 'package:rooklab/training/puzzles.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/woodpecker.dart';

/// How many puzzles of a collection fit.
final _countProvider = FutureProvider.autoDispose
    .family<int, ({Download? collection, PuzzleChoice choice})>((ref, asked) {
      final choice = asked.choice;
      return ref
          .watch(puzzlesOfProvider(asked.collection))
          .count(lowest: choice.lowest, highest: choice.highest, themes: choice.themes);
    });

/// Asks what a new set of puzzles is for, and what it is made of. Everything has an answer from the start, so nobody has
/// to choose anything.
class NewSetScreen extends ConsumerStatefulWidget {
  const NewSetScreen({super.key, this.method = SetMethod.spaced});

  /// What is chosen when the page opens.
  final SetMethod method;

  @override
  ConsumerState<NewSetScreen> createState() => _NewSetScreenState();
}

class _NewSetScreenState extends ConsumerState<NewSetScreen> {
  late SetMethod _method = widget.method;

  final _name = TextEditingController();

  /// Empty for mixed puzzles.
  final _themes = <PuzzleTheme>{};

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

  SpacedPlan _spacedPlan = const SpacedPlan();
  WoodpeckerPlan _woodpeckerPlan = usualPlan;

  /// Stays in sight while the next one is being found out.
  int? _count;

  bool _isCreating = false;
  bool _showsMore = false;

  /// What is open stays open when a phone is turned, which moves these to another place.
  final _linesKey = GlobalKey();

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
    themes: {..._themes},
    lowest: _range.start <= _lowest ? 0 : _range.start.round(),
    highest: _range.end >= _highest ? 4000 : _range.end.round(),
  );

  Download? _collection() => switch (_chosen) {
    final chosen? when ref.watch(isReadyProvider(chosen)) => chosen,
    _ => null,
  };

  /// Says what is in it, and is different from the names of the other sets.
  String _usualName(AppLocalizations l10n) {
    final name = _themes.isEmpty ? l10n.mixedPuzzles : _themes.inWords(l10n);
    final others = {
      for (final set in ref.watch(spacedProvider)) set.name,
      for (final set in ref.watch(woodpeckerProvider)) set.name,
    };
    return [
      name,
      for (var number = 2; number <= others.length + 1; number++) '$name $number',
    ].firstWhere((it) => !others.contains(it));
  }

  /// Makes the set, and returns the address of its page. Null if there were no puzzles.
  Future<String?> _create(Download? collection, String name) async {
    final source = ref.read(puzzlesOfProvider(collection));
    final random = ref.read(puzzleRandomProvider);
    switch (_method) {
      case SetMethod.spaced:
        final id = await ref
            .read(spacedProvider.notifier)
            .create(
              name: name,
              source: source,
              choice: _choice,
              count: _size,
              plan: _spacedPlan,
              random: random,
            );
        return id == null ? null : spacedSetLocation(id);
      case SetMethod.woodpecker:
        final id = await ref
            .read(woodpeckerProvider.notifier)
            .create(
              name: name,
              source: source,
              choice: _choice,
              count: _size,
              plan: _woodpeckerPlan,
              random: random,
            );
        return id == null ? null : setLocation(id);
    }
  }

  Future<void> _createAndStart(Download? collection, String usualName) async {
    final messages = ScaffoldMessenger.of(context);
    final l10n = AppLocalizations.of(context);
    setState(() => _isCreating = true);
    final name = _name.text.trim();
    String? location;
    try {
      location = await _create(collection, name.isEmpty ? usualName : name);
    } on Object catch (error, stackTrace) {
      reportStorageError(error, stackTrace, 'while making a set of puzzles');
    }
    if (!mounted) return;
    if (location != null) return context.go('$location/train');
    setState(() => _isCreating = false);
    messages
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(l10n.setNotCreated)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final collection = _collection();
    final count = _count =
        ref.watch(_countProvider((collection: collection, choice: _choice))).value ?? _count;
    final usualName = _usualName(l10n);
    final level = ref.watch(
      trainingProvider.select(
        (state) => state.puzzlesUntilRating > 0
            ? l10n.findingLevel(state.puzzlesUntilRating)
            : l10n.yourRatingIs(state.puzzleRating),
      ),
    );

    Widget create({bool isBeside = false}) => _Create(
      isBeside: isBeside,
      text: switch (count) {
        null => '',
        > 0 when count < _size => l10n.fewerPuzzles(count),
        _ => l10n.puzzlesToChooseFrom(count),
      },
      onCreate: _isCreating || (count ?? 0) == 0
          ? null
          : () => unawaited(_createAndStart(collection, usualName)),
    );
    final choices = [
      StatisticsTitle(l10n.yourSet, top: 8),
      FoldingLines(_lines(l10n, level), key: _linesKey),
      const SizedBox(height: 4),
      _more(l10n, collection, usualName),
    ];
    final question = [
      StatisticsTitle(l10n.setMethodTitle, top: 8),
      _Methods(_method, onSelected: (method) => setState(() => _method = method)),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = math.min(constraints.maxWidth, PageWidth.full.pixels) - 32;
        final hasColumns = columnsIn(context, width, minWidth: setColumnWidth) > 1;
        return TrainingPage(
          title: l10n.newSet,
          width: PageWidth.full,
          onBack: () => context.go(setsLocation),
          backLabel: l10n.backToSets,
          bottom: hasColumns ? null : create(),
          child: hasColumns
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // The button below it stays in sight, however low the window is.
                          Flexible(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: question,
                              ),
                            ),
                          ),
                          create(isBeside: true),
                        ],
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(8, 0, 16, 24),
                        children: choices,
                      ),
                    ),
                  ],
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [...question, const SizedBox(height: 12), ...choices],
                ),
        );
      },
    );
  }

  /// What the set is made of, and how much of it there is on a day.
  List<Fold> _lines(AppLocalizations l10n, String level) => [
    (label: l10n.setThemes, value: _themes.inWords(l10n), builder: _themeChoice),
    (
      label: l10n.setDifficultyTitle,
      value: l10n.setDifficulty(
        switch ((_choice.lowest == 0, _choice.highest > _highest)) {
          (true, true) => 'all',
          (true, false) => 'upTo',
          (false, true) => 'from',
          _ => 'between',
        },
        _choice.lowest,
        _choice.highest,
      ),
      builder: (_) => _difficultyChoice(l10n, level),
    ),
    (label: l10n.setSizeTitle, value: l10n.puzzlesInSet(_size), builder: _sizeChoice),
    switch (_method) {
      SetMethod.spaced => (
        label: l10n.dailyTitle,
        value: l10n.dailyValue(dailyWith(_spacedPlan)),
        builder: (_) => DailySlider(
          _spacedPlan,
          hasTitle: false,
          onChanged: (plan) => setState(() => _spacedPlan = plan),
        ),
      ),
      SetMethod.woodpecker => (
        label: l10n.howOftenTitle,
        value: l10n.howOftenValue(_woodpeckerPlan.cycles),
        builder: (_) => CyclesSlider(
          _woodpeckerPlan,
          hasTitle: false,
          onChanged: (plan) => setState(() => _woodpeckerPlan = plan),
        ),
      ),
    },
  ];

  Widget _themeChoice(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void change(VoidCallback change) {
      setState(change);
      SelectionFeedback.give(context);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _About(l10n.aboutSomeThemes),
        const SizedBox(height: 4),
        FilterChip(
          label: Text(l10n.mixedThemes),
          selected: _themes.isEmpty,
          onSelected: (_) => change(_themes.clear),
        ),
        ThemeChips(
          chipOf: (theme) => FilterChip(
            label: Text(theme.label(l10n)),
            selected: _themes.contains(theme),
            onSelected: (isChosen) =>
                change(() => isChosen ? _themes.add(theme) : _themes.remove(theme)),
          ),
        ),
      ],
    );
  }

  Widget _difficultyChoice(AppLocalizations l10n, String level) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _About(level),
      RangeSlider(
        values: _range,
        min: _lowest.toDouble(),
        max: _highest.toDouble(),
        divisions: (_highest - _lowest) ~/ _step,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
        semanticFormatterCallback: (value) => '${value.round()}',
        onChanged: (range) {
          // Room for some puzzles stays between them.
          final end = math.max(range.end, _lowest + 100.0);
          setState(() => _range = RangeValues(math.min(range.start, end - 100), end));
        },
      ),
    ],
  );

  Widget _sizeChoice(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _About(switch (_method) {
          SetMethod.spaced => l10n.spacedSizeHint,
          SetMethod.woodpecker => l10n.setSizeHint,
        }),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          children: [
            for (final size in setSizes)
              ChoiceChip(
                label: Text('$size'),
                selected: _size == size,
                onSelected: (_) {
                  setState(() => _size = size);
                  SelectionFeedback.give(context);
                },
              ),
          ],
        ),
      ],
    );
  }

  /// What hardly anybody changes.
  Widget _more(AppLocalizations l10n, Download? collection, String usualName) {
    final theme = Theme.of(context);
    return Material(
      type: MaterialType.transparency,
      borderRadius: AppTheme.cardRadius,
      clipBehavior: Clip.antiAlias,
      child: FoldingLine(
        label: Text(
          l10n.moreAboutSet,
          style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
        ),
        isOpen: _showsMore,
        onTap: () => setState(() => _showsMore = !_showsMore),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 8),
            TextField(
              controller: _name,
              decoration: InputDecoration(
                labelText: l10n.setName,
                hintText: usualName,
                floatingLabelBehavior: FloatingLabelBehavior.always,
              ),
            ),
            const SizedBox(height: 20),
            SettingTitle(l10n.chooseCollection),
            PuzzleCollections(
              selected: collection,
              onSelected: (collection) => setState(() => _chosen = collection),
            ),
            const SizedBox(height: 20),
            ...switch (_method) {
              SetMethod.spaced => [
                SpacedPlanFields(
                  _spacedPlan,
                  hasDaily: false,
                  onChanged: (plan) => setState(() => _spacedPlan = plan),
                ),
                const SizedBox(height: 8),
                _About(l10n.moreOptionsLater),
              ],
              SetMethod.woodpecker => [
                PlanFields(
                  _woodpeckerPlan,
                  hasCycles: false,
                  onChanged: (plan) => setState(() => _woodpeckerPlan = plan),
                ),
              ],
            },
          ],
        ),
      ),
    );
  }
}

/// What a line is about, while it is open.
class _About extends StatelessWidget {
  const _About(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.bodyMedium
        ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
  );
}

/// What somebody can want from a set, with the names of the methods that lead there.
class _Methods extends StatelessWidget {
  const _Methods(this.selected, {required this.onSelected});

  final SetMethod selected;
  final ValueChanged<SetMethod> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void select(SetMethod? method) {
      onSelected(method!);
      SelectionFeedback.give(context);
    }

    final cards = [
      for (final (method, icon, title, text) in [
        (
          SetMethod.spaced,
          const AccentIcon(Icons.event_repeat, accent: Accent.green),
          l10n.wantToRemember,
          l10n.wantToRememberHow,
        ),
        (
          SetMethod.woodpecker,
          const AccentIcon.drawn(WoodpeckerIcon(), accent: Accent.brick),
          l10n.wantToSee,
          l10n.wantToSeeHow,
        ),
      ])
        _MethodCard(
          icon: icon,
          title: title,
          text: text,
          method: method,
          isSelected: method == selected,
          onTap: () => select(method),
        ),
    ];
    return RadioGroup<SetMethod>(
      groupValue: selected,
      onChanged: select,
      child: LayoutBuilder(
        builder: (context, constraints) =>
            columnsIn(context, constraints.maxWidth, minWidth: 320) == 1
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, spacing: 8, children: cards)
            // Next to each other, both are as high as the one with more text.
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: [for (final card in cards) Expanded(child: card)],
                ),
              ),
      ),
    );
  }
}

/// One of the [_Methods], which can be tapped anywhere.
class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.icon,
    required this.title,
    required this.text,
    required this.method,
    required this.isSelected,
    required this.onTap,
  });

  final Widget icon;
  final String title;
  final String text;
  final SetMethod method;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Card(
        shape: RoundedRectangleBorder(
          borderRadius: AppTheme.cardRadius,
          side: BorderSide(
            width: 2,
            color: isSelected ? theme.colorScheme.primary : Colors.transparent,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Row(
              children: [
                icon,
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 2,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      Text(
                        text,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Radio<SetMethod>(value: method),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How many puzzles there are for this, and the button that makes the set.
class _Create extends StatelessWidget {
  const _Create({required this.text, required this.onCreate, this.isBeside = false});

  final String text;
  final VoidCallback? onCreate;

  /// Whether something else is on the right of it.
  final bool isBeside;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      top: false,
      left: false,
      right: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 8, isBeside ? 8 : 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                text,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium
                    ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ),
            FilledButton.icon(
              onPressed: onCreate,
              icon: const Icon(Icons.play_arrow),
              label: Text(l10n.createAndStart),
            ),
          ],
        ),
      ),
    );
  }
}

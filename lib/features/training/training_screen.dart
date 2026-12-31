import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/woodpecker_icon.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/features/training/own_puzzles_entry.dart';
import 'package:rooklab/features/training/spaced_words.dart';
import 'package:rooklab/features/training/streak_and_storm.dart';
import 'package:rooklab/features/training/today_card.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';
import 'package:rooklab/training/woodpecker.dart';

/// Leads to everything that can be trained, and says what is due.
class TrainingScreen extends ConsumerStatefulWidget {
  const TrainingScreen({super.key, required this.boardMenu});

  /// Leads to the board. The training does not know the feature that has it.
  final Widget boardMenu;

  @override
  ConsumerState<TrainingScreen> createState() => _TrainingScreenState();
}

class _TrainingScreenState extends ConsumerState<TrainingScreen> {
  /// The app can stay open overnight, and then there is more to repeat.
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () => ref.read(trainingProvider.notifier).refresh(),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(trainingProvider);
    final due = ref.watch(dueProvider);
    // Before a game is analysed there are no puzzles from it, so until then they come last.
    final hasAnalysedGames = ref.watch(puzzlePlayersProvider.select((it) => it.isNotEmpty));

    Widget entry(
      TrainingKind kind, {
      required IconData icon,
      required Accent accent,
      required String title,
      required String text,
      required String path,
    }) {
      final count = switch (kind) {
        TrainingKind.mistake => due.whereType<DueMistake>().length,
        TrainingKind.opening => due.whereType<DueOpening>().length,
        TrainingKind.repertoire => due.whereType<DuePosition>().length,
        TrainingKind.trap => due.whereType<DueTrap>().length,
        TrainingKind.puzzle || TrainingKind.ownPuzzle => 0,
      };
      final reviews = state.reviews(kind);
      return _Entry(
        icon: icon,
        accent: accent,
        title: title,
        text: text,
        status: switch (kind) {
          _ when count > 0 => l10n.dueCount(count),
          TrainingKind.puzzle when state.puzzlesUntilRating > 0 => l10n.ratingComes,
          TrainingKind.puzzle => l10n.ratingIs(state.puzzleRating),
          TrainingKind.trap => l10n.trapsKnown(
            reviews.where((it) => it.level > 0).length,
            Trap.values.length,
          ),
          _ when reviews.isEmpty => null,
          _ => l10n.dueCount(0),
        },
        isDue: count > 0,
        path: path,
      );
    }

    final woodpecker = statusOf(ref.watch(woodpeckerProvider), l10n, state);
    final spaced = spacedStatusOf(ref.watch(spacedProvider), l10n, state.today);
    final groups = [
      _Group(l10n.puzzles, [
        entry(
          TrainingKind.puzzle,
          icon: Icons.extension_outlined,
          accent: Accent.blue,
          title: l10n.puzzles,
          text: l10n.puzzlesIntro,
          path: '/training/puzzles',
        ),
        const StreakAndStorm(),
        _Entry(
          drawing: const WoodpeckerIcon(),
          accent: Accent.brick,
          title: l10n.woodpecker,
          text: l10n.woodpeckerIntro,
          status: woodpecker?.text,
          isDue: woodpecker?.isWaiting ?? false,
          path: setsLocation,
        ),
        _Entry(
          icon: Icons.event_repeat,
          accent: Accent.green,
          title: l10n.spaced,
          text: l10n.spacedIntro,
          status: spaced?.text,
          isDue: spaced?.isWaiting ?? false,
          path: spacedLocation,
        ),
        if (hasAnalysedGames)
          const OwnPuzzlesEntry()
        else
          _Entry(
            icon: Icons.lightbulb_outline,
            accent: Accent.petrol,
            title: l10n.ownPuzzles,
            text: l10n.ownPuzzlesIntro,
            path: ownPuzzlesLocation,
          ),
      ]),
      _Group(l10n.groupYourGames, [
        entry(
          TrainingKind.mistake,
          icon: Icons.replay,
          accent: Accent.brick,
          title: l10n.yourMistakes,
          text: l10n.mistakesIntro,
          path: '/training/mistakes',
        ),
        _Entry(
          icon: Icons.insights,
          accent: Accent.blue,
          title: l10n.insightsTitle,
          text: l10n.insightsIntro,
          path: '/training/insights',
        ),
      ]),
      _Group(l10n.openingsTitle, [
        entry(
          TrainingKind.opening,
          icon: Icons.account_tree_outlined,
          accent: Accent.green,
          title: l10n.explorer,
          text: l10n.openingsIntro,
          path: '/training/openings',
        ),
        entry(
          TrainingKind.repertoire,
          icon: Icons.checklist,
          accent: Accent.petrol,
          title: l10n.repertoires,
          text: l10n.repertoiresIntro,
          path: '/training/repertoire',
        ),
        entry(
          TrainingKind.trap,
          icon: Icons.warning_amber,
          accent: Accent.amber,
          title: l10n.trapsTitle,
          text: l10n.trapsIntro,
          path: '/training/traps',
        ),
      ]),
    ];

    return PageFrame(
      title: Text(l10n.destinationTraining),
      actions: [widget.boardMenu],
      body: LayoutBuilder(
        builder: (context, constraints) {
          final columns = columnsIn(context, constraints.maxWidth, minWidth: 300, max: 3);
          return ListView(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
            children: [
              const TodayCard(),
              if (columns == 3)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final (index, group) in groups.indexed) ...[
                      if (index > 0) const SizedBox(width: 16),
                      Expanded(child: group),
                    ],
                  ],
                )
              else
                ...groups,
            ],
          );
        },
      ),
    );
  }
}

/// Some entries that belong together, below each other.
class _Group extends StatelessWidget {
  const _Group(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 20, 4, 4),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
      for (final child in children) Padding(padding: const EdgeInsets.only(top: 4), child: child),
    ],
  );
}

class _Entry extends StatelessWidget {
  const _Entry({
    this.icon,
    this.drawing,
    required this.accent,
    required this.title,
    required this.text,
    this.status,
    this.isDue = false,
    required this.path,
  });

  final IconData? icon;

  /// If there is no icon for it.
  final Widget? drawing;

  final Accent accent;
  final String title;
  final String text;
  final String? status;

  /// Whether something is waiting for the user.
  final bool isDue;

  final String path;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AsButton(
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: AppTheme.cardRadius,
          onTap: () => context.go(path),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 10),
            child: Row(
              children: [
                if (drawing case final drawing?)
                  AccentIcon.drawn(drawing, accent: accent)
                else
                  AccentIcon(icon!, accent: accent),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: theme.textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        text,
                        style: theme.textTheme.bodyMedium?.copyWith(color: colors.onSurfaceVariant),
                      ),
                      if (status case final status?) ...[
                        const SizedBox(height: 2),
                        Text(
                          status,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: isDue ? colors.primary : colors.onSurfaceVariant,
                            fontWeight: isDue ? FontWeight.w700 : null,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

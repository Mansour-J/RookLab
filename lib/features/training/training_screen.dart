import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/features/training/own_puzzle_words.dart';
import 'package:rooklab/features/training/own_puzzles_entry.dart';
import 'package:rooklab/features/training/streak_and_storm.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';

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
    final hasRoom = WindowSize.of(context) != WindowSize.compact;
    // Before a game is analysed there are no puzzles from it, so until then they come last.
    final hasAnalysedGames = ref.watch(puzzlePlayersProvider.select((it) => it.isNotEmpty));
    String due(TrainingKind kind) => l10n.dueCount(state.due(kind).length);

    final entries = [
      _Entry(
        icon: Icons.extension_outlined,
        title: l10n.puzzles,
        text: l10n.puzzlesIntro,
        status: l10n.ratingIs(state.puzzleRating),
        accent: Accent.blue,
        path: '/training/puzzles',
      ),
      _Entry(
        icon: Icons.replay,
        title: l10n.yourMistakes,
        text: l10n.mistakesIntro,
        status: state.reviews(TrainingKind.mistake).isEmpty ? null : due(TrainingKind.mistake),
        isDue: state.due(TrainingKind.mistake).isNotEmpty,
        accent: Accent.brick,
        path: '/training/mistakes',
      ),
      _Entry(
        icon: Icons.account_tree_outlined,
        title: l10n.openingsTitle,
        text: l10n.openingsIntro,
        status: state.reviews(TrainingKind.opening).isEmpty ? null : due(TrainingKind.opening),
        isDue: state.due(TrainingKind.opening).isNotEmpty,
        accent: Accent.green,
        path: '/training/openings',
      ),
      _Entry(
        icon: Icons.checklist,
        title: l10n.repertoires,
        text: l10n.repertoiresIntro,
        status: state.reviews(TrainingKind.repertoire).isEmpty
            ? null
            : due(TrainingKind.repertoire),
        isDue: state.due(TrainingKind.repertoire).isNotEmpty,
        accent: Accent.petrol,
        path: '/training/repertoire',
      ),
      _Entry(
        icon: Icons.warning_amber,
        title: l10n.trapsTitle,
        text: l10n.trapsIntro,
        status: l10n.trapsKnown(
          state.reviews(TrainingKind.trap).where((it) => it.level > 0).length,
          Trap.values.length,
        ),
        accent: Accent.amber,
        path: '/training/traps',
      ),
      _Entry(
        icon: Icons.show_chart,
        title: l10n.progressTitle,
        text: l10n.progressIntro,
        status: null,
        accent: Accent.plum,
        path: '/training/progress',
      ),
      _Entry(
        icon: Icons.insights,
        title: l10n.insightsTitle,
        text: l10n.insightsIntro,
        status: null,
        accent: Accent.blue,
        path: '/games/insights',
      ),
      if (!hasAnalysedGames)
        _Entry(
          icon: Icons.lightbulb_outline,
          title: l10n.ownPuzzles,
          text: l10n.ownPuzzlesIntro,
          status: null,
          accent: Accent.petrol,
          path: ownPuzzlesLocation,
        ),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.destinationTraining),
        actions: [widget.boardMenu, const SizedBox(width: 4)],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
            children: [
              const StreakAndStorm(),
              if (hasAnalysedGames) const OwnPuzzlesEntry(),
              if (hasRoom)
                for (var i = 0; i < entries.length; i += 2)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: entries[i]),
                          const SizedBox(width: 12),
                          Expanded(
                            child: i + 1 < entries.length ? entries[i + 1] : const SizedBox(),
                          ),
                        ],
                      ),
                    ),
                  )
              else
                for (final entry in entries)
                  Padding(padding: const EdgeInsets.only(bottom: 4), child: entry),
            ],
          ),
        ),
      ),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.icon,
    required this.accent,
    required this.title,
    required this.text,
    required this.status,
    this.isDue = false,
    required this.path,
  });

  final IconData icon;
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                AccentIcon(icon, accent: accent),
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

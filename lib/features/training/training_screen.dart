import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/entry_tile.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/training/first_start.dart';
import 'package:rooklab/features/training/own_games_words.dart';
import 'package:rooklab/features/training/set_words.dart';
import 'package:rooklab/features/training/today_card.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/pictures/scan_page.dart';
import 'package:rooklab/storage/run_table.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/runs.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/spaced_repetition.dart';
import 'package:rooklab/training/training.dart';
import 'package:rooklab/training/traps.dart';
import 'package:rooklab/training/woodpecker.dart';

/// The first page of the app: what is due today, and everything that can be trained. It is short on purpose, so that all
/// of it is in sight on most phones.
class TrainingScreen extends ConsumerStatefulWidget {
  const TrainingScreen({super.key, required this.boardMenu, required this.openBoard});

  /// Leads to the board. The training does not know the feature that has it.
  final Widget boardMenu;

  /// The same without the menu, for somebody who is here for the first time.
  final void Function(BuildContext context) openBoard;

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

  /// Where there is room for two columns, but only for a few rows: on phones held sideways.
  static const _lowHeight = 480.0;

  /// How much each of those needs, with the space around it.
  static const _minColumn = 340.0;

  static const _padding = EdgeInsets.fromLTRB(12, 4, 12, 24);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isNew = ref.watch(isNewUserProvider);
    return PageFrame(
      title: Text(l10n.destinationToday),
      actions: [widget.boardMenu],
      body: LayoutBuilder(
        builder: (context, constraints) {
          if (isNew) {
            return ListView(
              padding: _padding,
              children: [FirstStart(openBoard: widget.openBoard)],
            );
          }
          final isLow = constraints.maxHeight < _lowHeight;
          if (isLow && columnsIn(context, constraints.maxWidth, minWidth: _minColumn) > 1) {
            return const SingleChildScrollView(
              padding: _padding,
              child: TwoColumns(
                minWidth: _minColumn,
                gap: 12,
                // So the right one is no higher than the window.
                left: [
                  TodayCard(),
                  SizedBox(height: _Entries._gap),
                  _Entries(_Part.ownGames),
                ],
                right: [_Entries(_Part.others)],
              ),
            );
          }
          return ListView(
            padding: _padding,
            children: [const TodayCard(), GroupTitle(l10n.groupTrain), const _Entries(_Part.all)],
          );
        },
      ),
    );
  }
}

enum _Part { all, ownGames, others }

/// Everything that can be trained, in one style. The games of the user are one of them and no more: all that is about
/// them is on their own page.
class _Entries extends ConsumerWidget {
  const _Entries(this.part);

  final _Part part;

  static const _gap = 8.0;

  /// What a record in Streak or Storm says.
  static String _recordOf(RunRecord record, AppLocalizations l10n) => switch (record) {
    (best: _, :final open?) => l10n.goOnAt(open),
    (:final best?, open: _) => l10n.yourBest(best),
    _ => l10n.noRunYet,
  };

  /// How well the repertoires of the user are prepared. With several, from the worst to the best.
  static String _coverageOf(WidgetRef ref, AppLocalizations l10n) {
    final percents = [
      for (final saved in ref.watch(savedRepertoiresProvider))
        if (saved.repertoire.positions.isNotEmpty) ?ref.watch(coverageProvider(saved.id))?.percent,
    ]..sort();
    if (percents.isEmpty) return l10n.whatYouPlay;
    final (lowest, highest) = (percents.first, percents.last);
    return lowest == highest ? l10n.covered(lowest) : l10n.coveredFromTo(lowest, highest);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(trainingProvider);
    final due = ref.watch(dueProvider);
    final runs = ref.watch(runsProvider);
    final mistakes = due.whereType<DueMistake>().length;
    final studies = ref.watch(studiesProvider.select((all) => all.length));
    final traps = state.reviews(TrainingKind.trap).where((it) => it.level > 0).length;

    /// What waits is more important than what there is to say otherwise.
    String dueOr(int count, String Function() otherwise) =>
        count > 0 ? l10n.toRepeat(count) : otherwise();

    EntryTile entry(
      IconData icon,
      Accent accent,
      String title,
      String text,
      String path, {
      bool hasArrow = false,
    }) => EntryTile(
      icon: icon,
      accent: accent,
      title: title,
      text: text,
      hasArrow: hasArrow,
      onTap: () => context.go(path),
    );

    EntryTile ownGames({required bool hasArrow}) => entry(
      Icons.insights,
      Accent.brick,
      l10n.ownGamesTitle,
      mistakes > 0 ? l10n.mistakesToRepeat(mistakes) : l10n.ownGamesIntro,
      ownGamesLocation,
      hasArrow: hasArrow,
    );

    if (part == _Part.ownGames) return ownGames(hasArrow: true);

    final others = [
      entry(
        Icons.extension_outlined,
        Accent.blue,
        l10n.puzzles,
        state.puzzlesUntilRating > 0 ? l10n.ratingComes : l10n.ratingIs(state.puzzleRating),
        '/training/puzzles',
      ),
      entry(
        Icons.style_outlined,
        Accent.brick,
        l10n.puzzleSets,
        setsStatusOf(
              l10n,
              state.today,
              spaced: ref.watch(spacedProvider),
              woodpecker: ref.watch(woodpeckerProvider),
              fresh: ref.watch(waitingProvider(DuePart.withoutMistakes)).fresh?.puzzles.length ?? 0,
            ) ??
            l10n.puzzleSetsIntro,
        setsLocation,
      ),
      entry(
        Icons.local_fire_department,
        Accent.brick,
        l10n.streak,
        _recordOf(runs[RunKind.streak]!, l10n),
        '/training/streak',
      ),
      entry(
        Icons.bolt,
        Accent.amber,
        l10n.storm,
        _recordOf(runs[RunKind.storm]!, l10n),
        '/training/storm',
      ),
      entry(
        Icons.account_tree_outlined,
        Accent.green,
        l10n.explorerShort,
        dueOr(due.whereType<DueOpening>().length, () => l10n.whatPeoplePlay),
        '/training/openings',
      ),
      entry(
        Icons.checklist,
        Accent.petrol,
        l10n.repertoireShort,
        dueOr(due.whereType<DuePosition>().length, () => _coverageOf(ref, l10n)),
        '/training/repertoire',
      ),
      entry(
        Icons.warning_amber,
        Accent.amber,
        l10n.trapsTitle,
        dueOr(due.whereType<DueTrap>().length, () => l10n.trapsKnown(traps, Trap.values.length)),
        '/training/traps',
      ),
      entry(
        Icons.collections_bookmark_outlined,
        Accent.green,
        l10n.studies,
        dueOr(
          due.whereType<DueStudy>().length,
          () => studies > 0 ? l10n.studyIn(studies) : l10n.studiesIntro,
        ),
        '/training/studies',
      ),
      entry(
        Icons.document_scanner_outlined,
        Accent.blue,
        l10n.scanTitle,
        l10n.scanTileText,
        scanLocation,
      ),
      entry(
        Icons.show_chart,
        Accent.plum,
        l10n.progressTitle,
        state.daysInARow > 0 ? l10n.daysInARowCount(state.daysInARow) : l10n.progressIntro,
        '/training/progress',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final hasThree = columnsIn(context, width, minWidth: 220, max: 3) == 3;
        InColumns inColumns(List<Widget> children) => InColumns(
          // Two of them already fit on a small phone.
          minWidth: hasThree ? 220 : 160,
          gap: _gap,
          isEven: true,
          children: children,
        );
        if (part == _Part.others) return inColumns(others);
        // Its title needs a whole row where there are only two.
        return hasThree
            ? inColumns([ownGames(hasArrow: false), ...others])
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: _gap,
                children: [ownGames(hasArrow: true), inColumns(others)],
              );
      },
    );
  }
}

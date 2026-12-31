import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/entry_tile.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/picture_card.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/import_games.dart';
import 'package:rooklab/features/games/last_game_card.dart';
import 'package:rooklab/features/games/new_games_button.dart';
import 'package:rooklab/features/games/own_accounts.dart';
import 'package:rooklab/features/games/own_name.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/who_are_you.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/own_puzzles/own_puzzles.dart';
import 'package:rooklab/training/due.dart';

/// The mistakes from the games of the user, as a card. Where there are none to repeat, [analyse] leads to more.
typedef MistakesBuilder = Widget Function({
  required CardShape shape,
  required double boardSize,
  required Widget analyse,
});

/// Everything that the user can learn from their own games, in one place. Before they have said who they are, it asks for
/// that, and says what there will be.
class OwnGamesScreen extends ConsumerStatefulWidget {
  const OwnGamesScreen({
    super.key,
    required this.location,
    required this.puzzlesLocation,
    required this.mistakes,
    required this.finding,
    required this.accuracy,
  });

  /// The address of this page. What it leads to is below it, so that going back leads here.
  final String location;
  final String puzzlesLocation;

  /// The games do not know the features that have these. The app brings them together.
  final MistakesBuilder mistakes;
  final Widget finding;
  final Widget accuracy;

  @override
  ConsumerState<OwnGamesScreen> createState() => _OwnGamesScreenState();
}

/// How the parts of the page stand, by the room that there is for them.
enum _Layout {
  /// Phones.
  column,

  /// Phones held sideways: two columns that are not high.
  low,

  /// Tablets: one column, and what belongs together side by side.
  tablet,

  /// Tablets held sideways: on the left what to do next, with a board that is large enough to think about.
  beside,

  /// Desktop windows.
  across;

  static _Layout of(BuildContext context, BoxConstraints constraints) {
    final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
    return switch (constraints.maxWidth / scale) {
      < 600 => column,
      _ when constraints.maxHeight < 540 => low,
      < 900 => tablet,
      < 1200 => beside,
      _ => across,
    };
  }

  /// Whether the title has room for who the user is.
  bool get hasNameInTitle => this == low || this == across;
}

class _OwnGamesScreenState extends ConsumerState<OwnGamesScreen> {
  static const _group = UserGames();
  static const _gap = 12.0;
  static const _padding = EdgeInsets.fromLTRB(12, 4, 12, 24);

  /// It is also there below the pages that it leads to. Whoever opens one of those by its address has not opened this one.
  bool _isOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final isOpen = ModalRoute.isCurrentOf(context) ?? true;
    if (isOpen && !_isOpen) _look();
    _isOpen = isOpen;
  }

  /// Not while the page is being built.
  void _look() => Future.microtask(() {
    if (mounted) ref.read(lookQuietlyProvider)();
  });

  /// Keeps what somebody is writing when they turn the phone, which moves the field.
  final _nameKey = GlobalKey();

  String get _insights => '${widget.location}/insights';

  String _tab(PlayerTab tab) => '$_insights${tab.pathFor(_group)}';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hasName = ref.watch(accountsProvider(_group).select((it) => it.isNotEmpty));
    final hasGames = ref.watch(groupedGamesProvider(_group).select((it) => it.isNotEmpty));
    final isLooking = ref.watch(isLookingProvider);
    // Whoever says here that they are a player whom the app knows already has not been looked for yet.
    ref.listen(accountsProvider(_group), (before, after) {
      if (_isOpen && after.any((it) => !(before ?? const []).contains(it))) _look();
    });
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = _Layout.of(context, constraints);
        final button = NewGamesButton(
          isLoading: isLooking,
          onPressed: () => ref.read(lookForGamesProvider)(_group),
        );
        return PageFrame(
          leading: IconButton(
            onPressed: () => context.go('/training'),
            tooltip: l10n.backToToday,
            icon: const Icon(Icons.arrow_back),
          ),
          title: Text(l10n.ownGamesTitle),
          actions: [
            if (hasName && layout.hasNameInTitle) ...[
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: const OwnAccounts(isInTitle: true),
              ),
              const SizedBox(width: 8),
              button,
            ],
          ],
          body: ListView(
            // Whoever has scrolled to the button that finds their games sees them from the top.
            key: ValueKey(hasName || hasGames),
            padding: _padding,
            children: !hasName && !hasGames
                ? [_AtFirst(nameKey: _nameKey, puzzlesLocation: widget.puzzlesLocation)]
                : [
                    if (!hasName)
                      const Padding(
                        padding: EdgeInsets.only(bottom: _gap),
                        child: _AddName(),
                      ),
                    ..._later(
                      context,
                      layout,
                      constraints,
                      accounts: !hasName || layout.hasNameInTitle ? null : _NameRow(button: button),
                    ),
                  ],
          ),
        );
      },
    );
  }

  /// What the page is for, once there is somebody whose games these are.
  List<Widget> _later(
    BuildContext context,
    _Layout layout,
    BoxConstraints constraints, {
    required Widget? accounts,
  }) {
    final l10n = AppLocalizations.of(context);
    final hasFinding = ref.watch(
      allInsightsProvider(_group).select((it) => it.mainFinding != null),
    );
    final isLooking = ref.watch(isLookingProvider);
    final hasEntries = ref.watch(playerEntriesProvider(_group).select((it) => it.isNotEmpty));
    final lastGame = LastGameCard(
      isLoading: isLooking,
      isUnanswered: ref.watch(isUnansweredProvider),
      locationOf: (id) => gameLocation(id, from: widget.location),
      allGames: _tab(PlayerTab.games),
    );
    Widget mistakes(CardShape shape, double boardSize) => widget.mistakes(
      shape: shape,
      boardSize: boardSize,
      analyse: AnalyseSomeGames(
        otherwise: FilledButton.tonal(
          // The first answer of the site puts the button for the engine here. Nobody should press that by accident.
          onPressed: isLooking && !hasEntries ? null : () => context.go(_tab(PlayerTab.games)),
          child: Text(l10n.allYourGames),
        ),
      ),
    );
    const space = SizedBox(height: _gap);
    final width = math.min(constraints.maxWidth, PageWidth.full.pixels) - _padding.horizontal;
    final tiles = _tiles(
      isInOneRow:
          (layout == _Layout.tablet || layout == _Layout.across) &&
          columnsIn(context, width, minWidth: _tileWidth, max: 4) == 4,
    );
    final more = [GroupTitle(l10n.moreAboutGames), tiles];

    switch (layout) {
      case _Layout.column:
        return [
          ?accounts,
          mistakes(CardShape.small, 88),
          space,
          lastGame,
          if (hasFinding) ...[space, widget.finding],
          ...more,
          space,
          widget.accuracy,
        ];
      case _Layout.low:
        return [
          _Beside(
            left: [mistakes(CardShape.small, 88), if (hasFinding) widget.finding],
            right: [lastGame, tiles],
          ),
          space,
          widget.accuracy,
        ];
      case _Layout.tablet:
        return [
          ?accounts,
          mistakes(CardShape.wide, 280),
          space,
          if (hasFinding)
            _Even([(flex: 1, child: lastGame), (flex: 1, child: widget.finding)])
          else
            lastGame,
          ...more,
          space,
          widget.accuracy,
        ];
      case _Layout.beside:
        // There is a gap below the button for new games already.
        final game = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [?accounts, lastGame],
        );
        final rest = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: more);
        if (ref.watch(duePartProvider(DuePart.mistakes)).isEmpty) {
          // Without a board there is room below the mistakes.
          return [
            _Beside(
              left: [
                mistakes(CardShape.small, 88),
                if (hasFinding) widget.finding,
                widget.accuracy,
              ],
              right: [game, rest],
            ),
          ];
        }
        // As large as the column, but the button has to stay in sight.
        final board = math.min((width - _gap) * 6 / 13 - 32, constraints.maxHeight - 250);
        return [
          _Beside(
            flex: (6, 7),
            left: [mistakes(CardShape.tall, math.max(120, board))],
            right: [game, if (hasFinding) widget.finding, rest, widget.accuracy],
          ),
        ];
      case _Layout.across:
        return [
          _Even([
            (flex: 4, child: mistakes(CardShape.wide, 190)),
            (flex: 3, child: lastGame),
            if (hasFinding) (flex: 3, child: widget.finding),
          ]),
          space,
          tiles,
          space,
          widget.accuracy,
        ];
    }
  }

  /// The least that one of the tiles needs.
  static const _tileWidth = 160.0;

  /// In one row, or two by two. Three and one below them would look like a mistake.
  Widget _tiles({required bool isInOneRow}) {
    final l10n = AppLocalizations.of(context);
    final insights = ref.watch(allInsightsProvider(_group));
    final open = ref.watch(openPuzzlesOfUserProvider);
    final rating = ref.watch(currentRatingsProvider(_group)).firstOrNull;
    final tiles = [
      for (final (icon, accent, title, text, path) in [
        (
          Icons.query_stats,
          Accent.blue,
          l10n.whatTheySay,
          switch (insights.accuracy) {
            final accuracy? => l10n.accuracyIs('${accuracy.round()}'),
            null => l10n.notAnalysed,
          },
          _tab(PlayerTab.insights),
        ),
        (
          Icons.lightbulb_outline,
          Accent.petrol,
          l10n.puzzles,
          switch (open) {
            null => l10n.noneYet,
            0 => l10n.allSolved,
            _ => l10n.countToSolve(open),
          },
          widget.puzzlesLocation,
        ),
        (
          Icons.account_tree_outlined,
          Accent.green,
          l10n.yourOpenings,
          insights.openings.isEmpty ? l10n.whatYouPlay : l10n.countPlayed(insights.openings.length),
          _tab(PlayerTab.openings),
        ),
        // Only the sites know them.
        if (ref.watch(accountsProvider(_group)).isNotEmpty)
          (
            Icons.show_chart,
            Accent.plum,
            l10n.yourRatings,
            rating == null ? l10n.overTime : '${rating.speed.label(l10n)} ${rating.rating}',
            _tab(PlayerTab.ratings),
          ),
      ])
        EntryTile(
          icon: icon,
          accent: accent,
          title: title,
          text: text,
          onTap: () => context.go(path),
        ),
    ];
    return InColumns(
      minWidth: _tileWidth,
      max: isInOneRow ? tiles.length : 2,
      gap: 8,
      isEven: true,
      children: tiles,
    );
  }
}

/// Who the user is, with the button that asks the sites for more. Large text needs the whole width for each.
class _NameRow extends StatelessWidget {
  const _NameRow({required this.button});

  final Widget button;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 4),
    child: columnsIn(context, MediaQuery.widthOf(context), minWidth: 120) == 1
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [const OwnAccounts(), button],
          )
        : ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                const Expanded(child: OwnAccounts()),
                button,
              ],
            ),
          ),
  );
}

/// Two columns, whatever the room.
class _Beside extends StatelessWidget {
  const _Beside({required this.left, required this.right, this.flex = (1, 1)});

  final List<Widget> left;
  final List<Widget> right;
  final (int, int) flex;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    spacing: _OwnGamesScreenState._gap,
    children: [
      for (final (flex, children) in [(flex.$1, left), (flex.$2, right)])
        Expanded(
          flex: flex,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: _OwnGamesScreenState._gap,
            children: children,
          ),
        ),
    ],
  );
}

/// Cards beside each other, all as high as the highest.
class _Even extends StatelessWidget {
  const _Even(this.cards);

  final List<({int flex, Widget child})> cards;

  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: _OwnGamesScreenState._gap,
      children: [for (final (:flex, :child) in cards) Expanded(flex: flex, child: child)],
    ),
  );
}

/// The name of the user, or a file, and what they get for it.
class _AtFirst extends ConsumerWidget {
  const _AtFirst({required this.nameKey, required this.puzzlesLocation});

  final Key nameKey;
  final String puzzlesLocation;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return TwoColumns(
      minWidth: 340,
      gap: 12,
      left: [
        OwnName(key: nameKey),
        const SizedBox(height: 12),
        EntryTile(
          icon: Icons.folder_outlined,
          accent: Accent.blue,
          title: l10n.orChooseFile,
          text: l10n.staysHere,
          hasArrow: true,
          onTap: () => unawaited(importGames(context, ref)),
        ),
        // The games of others can have puzzles too, for whoever never says who they are.
        if (ref.watch(puzzlePlayersProvider).isNotEmpty) ...[
          const SizedBox(height: 8),
          EntryTile(
            icon: Icons.lightbulb_outline,
            accent: Accent.petrol,
            title: l10n.puzzles,
            text: l10n.puzzlesOfOthers,
            hasArrow: true,
            onTap: () => context.go(puzzlesLocation),
          ),
        ],
      ],
      right: const [_WhatYouFind()],
    );
  }
}

/// Says what the page will be, instead of being empty.
class _WhatYouFind extends StatelessWidget {
  const _WhatYouFind();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GroupTitle(l10n.thenYouFind),
        Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Column(
              children: [
                for (final (icon, accent, title, text) in [
                  (Icons.replay, Accent.brick, l10n.yourMistakes, l10n.mistakesIntro),
                  (Icons.insights, Accent.blue, l10n.whatToWorkOn, l10n.insightsIntro),
                  (Icons.lightbulb_outline, Accent.petrol, l10n.ownPuzzles, l10n.ownPuzzlesIntro),
                  (Icons.list_alt, Accent.green, l10n.allYourGames, l10n.allYourGamesIntro),
                ])
                  MergeSemantics(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Row(
                        children: [
                          Icon(icon, color: accent.of(context)),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: theme.textTheme.titleSmall?.copyWith(fontSize: 15),
                                ),
                                Text(
                                  text,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: theme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// For somebody whose games are from files, or were played here. They may play on a site too.
class _AddName extends StatefulWidget {
  const _AddName();

  @override
  State<_AddName> createState() => _AddNameState();
}

class _AddNameState extends State<_AddName> {
  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    if (_isOpen) {
      return Align(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: PageWidth.choices.pixels),
          child: const OwnName(),
        ),
      );
    }
    return EntryTile(
      icon: Icons.person_add_alt,
      accent: Accent.blue,
      title: l10n.playOnSite,
      text: l10n.oneNameIsEnough,
      hasArrow: true,
      onTap: () => setState(() => _isOpen = true),
    );
  }
}

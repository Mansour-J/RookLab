import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/filter_menu.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/games/add_player_dialog.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/library_game_card.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/player_icon.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// Shows what the games of a group say. With [onAnalyse] it can offer to analyse [count] more.
typedef InsightsBuilder = Widget Function({required int count, required VoidCallback onAnalyse});

/// A player, what their games say, and the games themselves. The games that belong to nobody have such
/// a page too.
class PlayerScreen extends ConsumerStatefulWidget {
  PlayerScreen(this.group, {required this.insights}) : super(key: ValueKey(group));

  final GameGroup group;

  /// The games do not know the feature that has them. The app brings both together.
  final InsightsBuilder insights;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

/// A game in the library, on the site, or both.
typedef _Entry = ({OnlineGame? online, GameRow? row, Side? side, String date});

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  final _search = TextEditingController();
  GameOutcome? _outcome;

  /// The links of the games that the user has chosen.
  final _chosen = <String>{};

  /// With fewer games, looking is faster than searching.
  static const _minToSearch = 8;

  /// Twice as many as it takes to say something, because some may be of no use.
  static const _toAnalyse = 20;

  GameGroup get _group => widget.group;

  /// Null for the games that belong to nobody.
  GamesOfPlayer? get _player => switch (_group) {
    final GamesOfPlayer player => player,
    _ => null,
  };

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// The games of the library and of the site, each once, the latest first.
  static List<_Entry> _merge(
    List<GroupedGame> library,
    List<OnlineGame> online,
    GamesOfPlayer? player,
  ) {
    final byLink = {for (final game in library) ?game.row.link: game};
    final onlineLinks = {for (final game in online) game.link};
    final date = DateFormat('yyyy.MM.dd');
    final entries = <_Entry>[
      for (final game in online)
        (
          online: game,
          row: byLink[game.link]?.row,
          side: game.sideOf(player!.name),
          date: date.format(game.playedAt),
        ),
      for (final (:row, :side) in library)
        if (!onlineLinks.contains(row.link))
          (online: null, row: row, side: side, date: row.date ?? ''),
    ];
    if (player == null) return entries;
    // Those of one day stay in the order that they have.
    final order = [for (var i = 0; i < entries.length; i++) i]
      ..sort(
        (a, b) => switch (entries[b].date.compareTo(entries[a].date)) {
          0 => a.compareTo(b),
          final byDate => byDate,
        },
      );
    return [for (final index in order) entries[index]];
  }

  bool _isShown(_Entry entry, InsightFilter filter, DateTime now) {
    final (:online, :row, :side, :date) = entry;
    if (filter.isActive &&
        !filter.lets(
          side: side,
          speed: online?.speed ?? GameSpeed.of(row?.timeControl),
          date: date,
          now: now,
        )) {
      return false;
    }
    if (_outcome != null && GameOutcome.of(online?.result ?? row!.result, side) != _outcome) {
      return false;
    }
    final text = [
      online?.white.name ?? row?.white ?? '',
      online?.black.name ?? row?.black ?? '',
      row?.event ?? '',
    ].join(' ').toLowerCase();
    return _search.text.toLowerCase().split(' ').every(text.contains);
  }

  /// Puts [games] into the library and analyses them. Returns their identifiers there.
  ///
  /// A month can have a thousand games, so this lets the app draw a frame now and then. It goes on when
  /// the user leaves the page in the meantime.
  Future<List<String>> _add(List<OnlineGame> games) async {
    final library = ref.read(gameLibraryProvider.notifier);
    final analyser = ref.read(gameAnalyserProvider.notifier);
    final player = _player!;
    final isUser = ref.read(playersProvider).find(player.site, player.name)?.isUser ?? false;
    final ids = <String>[];
    const portion = 10;
    for (var start = 0; start < games.length; start += portion) {
      if (start > 0) await Future<void>.delayed(Duration.zero);
      final readable = <Game>[];
      for (final game in games.skip(start).take(portion)) {
        try {
          readable.add(readGame(game.pgn).game);
        } on GameTextException {
          // Nothing to analyse then, and the others are still worth it.
        }
      }
      final added = library.add(readable, matchLinks: true, userName: isUser ? player.name : null);
      ids.addAll(added.map((it) => it.id));
    }
    analyser.analyse([
      for (final id in ids)
        if (!library.row(id)!.isAnalysed) id,
    ]);
    return ids;
  }

  String _locationOf(String id) => gameLocation(id, from: groupLocation(_group));

  Future<void> _open(_Entry entry) async {
    if (entry.row case final row?) return context.go(_locationOf(row.id));
    final ids = await _add([entry.online!]);
    if (!mounted) return;
    if (ids case [final id]) {
      context.go(_locationOf(id));
    } else {
      _tell(AppLocalizations.of(context).gameNotReadable);
    }
  }

  Future<void> _addChosen(List<OnlineGame> games) async {
    final chosen = [
      for (final game in games)
        if (_chosen.contains(game.link)) game,
    ];
    setState(_chosen.clear);
    final ids = await _add(chosen);
    if (mounted) _tell(AppLocalizations.of(context).gamesBeingAnalysed(ids.length));
  }

  /// Analyses the games of [entries]. Those of the site are added first.
  Future<void> _analyse(List<_Entry> entries) async {
    ref.read(gameAnalyserProvider.notifier).analyse([for (final entry in entries) ?entry.row?.id]);
    final online = [
      for (final entry in entries)
        if (entry.row == null) entry.online!,
    ];
    if (online.isNotEmpty) await _add(online);
  }

  void _tell(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  void _choose(VoidCallback change) {
    // A notice would cover the button that appears.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(change);
  }

  void _setIsUser(GamesOfPlayer player, {required bool isUser}) {
    ref.read(playersProvider.notifier).setIsUser(player.site, player.name, isUser: isUser);
    if (isUser) {
      ref.read(gameLibraryProvider.notifier).setUser(player.name, linkStart: player.site.address);
      ref.read(countProvider)(Event.playerClaim(player.site));
    }
    SelectionFeedback.give(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final player = _player;
    final row = player == null ? null : ref.watch(playersProvider).find(player.site, player.name);
    final online = player == null
        ? const PlayerGames(hasLoaded: true)
        : ref.watch(playerGamesProvider(player));
    final library = ref.watch(groupedGamesProvider(_group));
    final waiting = ref.watch(gameAnalyserProvider.select((it) => it.waiting)).toSet();
    final filter = ref.watch(insightFilterProvider(_group));
    final now = ref.read(clockProvider)();

    final all = _merge(library, online.games, player);
    final shown = all.where((entry) => _isShown(entry, filter, now)).toList();
    final toChoose = [
      for (final entry in shown)
        if (entry.row == null) entry.online!.link,
    ];
    final open = shown
        .where(
          (entry) => switch (entry.row) {
            final row? => !row.isAnalysed && !waiting.contains(row.id),
            null => true,
          },
        )
        .take(_toAnalyse)
        .toList();

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go('/games'),
          tooltip: l10n.backToPlayers,
          icon: const Icon(Icons.arrow_back),
        ),
        actions: [
          if (player != null)
            IconButton(
              onPressed: online.isLoading
                  ? null
                  : ref.read(playerGamesProvider(player).notifier).refresh,
              tooltip: l10n.refresh,
              icon: const Icon(Icons.refresh),
            ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: _chosen.isEmpty
          ? null
          : _ChosenBar(
              count: _chosen.length,
              onClear: () => setState(_chosen.clear),
              onAnalyse: () => _addChosen(online.games),
            ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: _Header(
                  player,
                  name: row?.name ?? player?.name ?? l10n.otherGames,
                  games: library,
                  online: online.games,
                  isUser: row?.isUser,
                  onIsUser: (isUser) => _setIsUser(player!, isUser: isUser),
                ),
              ),
              if (all.isNotEmpty)
                SliverToBoxAdapter(
                  child: widget.insights(count: open.length, onAnalyse: () => _analyse(open)),
                ),
              if (all.isNotEmpty)
                SliverToBoxAdapter(
                  child: _GamesHeader(
                    count: shown.length,
                    search: all.length >= _minToSearch ? _search : null,
                    onSearch: () => setState(() {}),
                    outcome: _outcome,
                    onOutcome: (outcome) => setState(() => _outcome = outcome),
                    toChoose: toChoose.length,
                    onChooseAll: () => _choose(() => _chosen.addAll(toChoose)),
                  ),
                ),
              SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (context, index) {
                  final entry = shown[index];
                  final (:online, :row, :side, date: _) = entry;
                  if (row != null) {
                    return LibraryGameCard(
                      row,
                      key: ValueKey(row.id),
                      side: side,
                      online: online,
                      onTap: () => _open(entry),
                    );
                  }
                  return _OnlineCard(
                    online!,
                    key: ValueKey(online.link),
                    side: side,
                    isChosen: _chosen.contains(online.link),
                    onOpen: () => _open(entry),
                    onChosen: (isChosen) => _choose(
                      () => isChosen ? _chosen.add(online.link) : _chosen.remove(online.link),
                    ),
                  );
                },
              ),
              SliverToBoxAdapter(
                child: player == null
                    ? _End(isEmpty: shown.isEmpty, hasGames: all.isNotEmpty)
                    : _OnlineEnd(player, online, isEmpty: shown.isEmpty),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Who it is, and how strong.
class _Header extends StatelessWidget {
  const _Header(
    this.player, {
    required this.name,
    required this.games,
    required this.online,
    required this.isUser,
    required this.onIsUser,
  });

  final GamesOfPlayer? player;
  final String name;
  final List<GroupedGame> games;
  final List<OnlineGame> online;

  /// Null until the site has said that there is such a player.
  final bool? isUser;

  final ValueChanged<bool> onIsUser;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final ratings = <GameSpeed, int>{};
    for (final game in online) {
      final side = game.sideOf(player!.name);
      // The latest come first.
      if ((game.speed, side == null ? null : game[side].rating) case (
        final speed?,
        final rating?,
      )) {
        ratings.putIfAbsent(speed, () => rating);
      }
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(
        children: [
          if (player case final player?)
            PlayerIcon(site: player.site, name: player.name, size: 64)
          else
            const AccentIcon(Icons.folder_outlined, accent: Accent.plum, size: 64),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(name, style: theme.textTheme.headlineSmall)),
                Text(
                  [
                    player?.site.title ?? l10n.aboutOtherGames,
                    if (games.isNotEmpty) l10n.keptCount(games.length),
                  ].join(' · '),
                  style: faint,
                ),
                if (ratings.isNotEmpty)
                  Text(
                    [
                      for (final speed in GameSpeed.values)
                        if (ratings[speed] case final rating?) '${speed.label(l10n)} $rating',
                    ].join(' · '),
                    style: theme.textTheme.titleSmall,
                  ),
                if (isUser case final isUser?)
                  FilterChip(label: Text(l10n.thisIsMe), selected: isUser, onSelected: onIsUser),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// What is above the list of games: ways to find some of them.
class _GamesHeader extends StatelessWidget {
  const _GamesHeader({
    required this.count,
    required this.search,
    required this.onSearch,
    required this.outcome,
    required this.onOutcome,
    required this.toChoose,
    required this.onChooseAll,
  });

  final int count;

  /// Null if there are too few games to search.
  final TextEditingController? search;

  final VoidCallback onSearch;
  final GameOutcome? outcome;
  final ValueChanged<GameOutcome?> onOutcome;

  /// How many games are not in the library yet.
  final int toChoose;

  final VoidCallback onChooseAll;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(l10n.gameCount(count), style: theme.textTheme.titleMedium),
          ),
          const SizedBox(height: 8),
          if (search case final search?) ...[
            TextField(
              controller: search,
              onChanged: (_) => onSearch(),
              decoration: InputDecoration(
                hintText: l10n.searchPlayers,
                prefixIcon: const Icon(Icons.search),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterMenu<GameOutcome>(
                label: l10n.anyOutcome,
                values: {for (final outcome in GameOutcome.values) outcome: outcome.label(l10n)},
                selected: outcome,
                onSelected: onOutcome,
              ),
              if (toChoose > 0)
                TextButton(onPressed: onChooseAll, child: Text(l10n.chooseAll(toChoose))),
            ],
          ),
        ],
      ),
    );
  }
}

/// What can be done with the games that the user has chosen.
class _ChosenBar extends StatelessWidget {
  const _ChosenBar({required this.count, required this.onClear, required this.onAnalyse});

  final int count;
  final VoidCallback onClear;
  final VoidCallback onAnalyse;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Row(
          children: [
            IconButton(onPressed: onClear, tooltip: l10n.chooseNone, icon: const Icon(Icons.close)),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton.icon(
                onPressed: onAnalyse,
                icon: const Icon(Icons.query_stats),
                label: Text(l10n.analyseCount(count)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _End extends StatelessWidget {
  const _End({required this.isEmpty, required this.hasGames});

  final bool isEmpty;

  /// Whether there are some that the search and the filter leave out.
  final bool hasGames;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: isEmpty
          ? Center(
              child: Text(
                hasGames ? l10n.nothingFound : l10n.noOtherGames,
                textAlign: TextAlign.center,
              ),
            )
          : null,
    );
  }
}

/// Below the games: older ones, and what went wrong.
class _OnlineEnd extends ConsumerWidget {
  const _OnlineEnd(this.player, this.state, {required this.isEmpty});

  final GamesOfPlayer player;
  final PlayerGames state;
  final bool isEmpty;

  Future<void> _correct(BuildContext context) async {
    final other = await showAddPlayerDialog(context, wrong: player);
    if (other != null && context.mounted) context.go(groupLocation(other));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(playerGamesProvider(player).notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      child: Column(
        children: [
          if (state.isLoading) ...[
            const SizedBox(height: 16),
            const SizedBox.square(dimension: 28, child: CircularProgressIndicator()),
            const SizedBox(height: 12),
            Text(l10n.loadingGames(player.site.title)),
          ] else if (state.problem case final problem?) ...[
            Notice.error(problem.explain(l10n, player)),
            const SizedBox(height: 12),
            if (problem == OnlineProblem.noSuchPlayer)
              FilledButton(
                onPressed: () => unawaited(_correct(context)),
                child: Text(l10n.changeName),
              )
            else
              FilledButton(
                onPressed: state.hasLoaded && state.next != null
                    ? controller.loadOlder
                    : controller.refresh,
                child: Text(l10n.tryAgain),
              ),
          ] else ...[
            if (isEmpty)
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(state.games.isEmpty ? l10n.noOnlineGames : l10n.nothingFound),
              ),
            if (state.next != null)
              OutlinedButton(onPressed: controller.loadOlder, child: Text(l10n.loadOlder)),
          ],
        ],
      ),
    );
  }
}

/// A game that is only on the site so far.
class _OnlineCard extends StatelessWidget {
  const _OnlineCard(
    this.game, {
    super.key,
    required this.side,
    required this.isChosen,
    required this.onOpen,
    required this.onChosen,
  });

  final OnlineGame game;
  final Side? side;
  final bool isChosen;
  final VoidCallback onOpen;
  final ValueChanged<bool> onChosen;

  /// Reading a game takes a few milliseconds, which adds up while a list is scrolled.
  static final _ends = Expando<({GameEnd? end})>();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final OnlineGame(:white, :black) = game;
    final end = (_ends[game] ??= (end: endOf(game.pgn))).end;
    return GameCard(
      end: end,
      white: (name: white.name, rating: white.rating, accuracy: null),
      black: (name: black.name, rating: black.rating, accuracy: null),
      result: game.result,
      side: side,
      speed: game.speed,
      details: DateFormat('yyyy-MM-dd').format(game.playedAt),
      onTap: onOpen,
      trailing: Checkbox(
        value: isChosen,
        semanticLabel: l10n.chooseGame,
        onChanged: (value) {
          onChosen(value ?? false);
          SelectionFeedback.give(context);
        },
      ),
    );
  }
}

extension on OnlineProblem {
  String explain(AppLocalizations l10n, GamesOfPlayer player) => switch (this) {
    OnlineProblem.noSuchPlayer => l10n.noSuchPlayer(player.name, player.site.title),
    OnlineProblem.notConnected => l10n.notConnected(player.site.title),
    OnlineProblem.tooManyRequests => l10n.tooManyRequests(player.site.title),
    OnlineProblem.siteFailed => l10n.siteFailed(player.site.title),
  };
}

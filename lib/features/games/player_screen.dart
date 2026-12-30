import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game_outcome.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/games/add_games.dart';
import 'package:rooklab/features/games/add_player_dialog.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/join_dialog.dart';
import 'package:rooklab/features/games/library_game_card.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/player_icon.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/storage/game_table.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// Shows what the games of a group say. With [onAnalyse] it can offer to analyse [count] more.
typedef InsightsBuilder = Widget Function({required int count, required VoidCallback onAnalyse});

/// A player, what their games say, and the games themselves. The games that belong to nobody have such
/// a page too.
class PlayerScreen extends ConsumerStatefulWidget {
  PlayerScreen(this.group, {required this.insights, this.hasBack = true, this.isChosen = true})
    : super(key: ValueKey(group));

  final GameGroup group;

  /// The games do not know the feature that has them. The app brings both together.
  final InsightsBuilder insights;

  /// Whether it leads back to the players. They can be beside it.
  final bool hasBack;

  /// Whether the user has opened it. In a wide window it also stands beside the players by itself. Then it
  /// asks no site for anything, because the user did not ask either.
  final bool isChosen;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

/// A game in the library, on the site, or both.
typedef _Entry = ({OnlineGame? online, GameRow? row, Side? side, String date});

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  final _search = TextEditingController();
  final _scroll = ScrollController();

  /// Whether the name at the top of the page is out of sight.
  bool _isNameHidden = false;

  /// Whether the user has asked for the games on a page that opened by itself.
  bool _hasAsked = false;

  /// The links of the games that the user has chosen.
  final _chosen = <String>{};

  /// With fewer games, looking is faster than searching.
  static const _minToSearch = 8;

  /// Twice as many as it takes to say something, because some may be of no use.
  static const _toAnalyse = 20;

  GameGroup get _group => widget.group;

  /// Where the name is behind the bar.
  static const _nameEnd = 48.0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      final isHidden = _scroll.offset > _nameEnd;
      if (isHidden != _isNameHidden) setState(() => _isNameHidden = isHidden);
    });
  }

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// The games of the library and of the site, each once, the latest first.
  static List<_Entry> _merge(
    List<GroupedGame> library,
    List<({GamesOfPlayer account, OnlineGame game})> online, {
    required bool byDate,
  }) {
    final byLink = {for (final game in library) ?game.row.link: game};
    final onlineLinks = {for (final (:game, account: _) in online) game.link};
    final date = DateFormat('yyyy.MM.dd');
    final entries = <_Entry>[
      for (final (:game, :account) in online)
        (
          online: game,
          row: byLink[game.link]?.row,
          side: game.sideOf(account.name),
          date: date.format(game.playedAt),
        ),
      for (final (:row, :side) in library)
        if (!onlineLinks.contains(row.link))
          (online: null, row: row, side: side, date: row.date ?? ''),
    ];
    if (!byDate) return entries;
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

  bool _isShown(_Entry entry, InsightFilter filter, String firstDate) {
    final (:online, :row, :side, :date) = entry;
    if (filter.isActive &&
        !filter.lets(
          side: side,
          speed: online?.speed ?? GameSpeed.of(row?.timeControl),
          date: date,
          firstDate: firstDate,
          outcome: GameOutcome.of(online?.result ?? row!.result, side),
        )) {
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
  Future<List<String>> _add(List<OnlineGame> games) => ref.read(addGamesProvider)(
    games,
    // Somebody else with several accounts is never the user.
    userName: switch (_group) {
      GamesOfPlayer(:final site, :final name)
          when ref.read(playersProvider).find(site, name)?.isUser ?? false =>
        name,
      _ => null,
    },
  );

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
    ref.read(claimPlayerProvider)(player, isUser: isUser);
    SelectionFeedback.give(context);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accounts = ref.watch(accountsProvider(_group));
    final online = [
      for (final account in accounts)
        // Watching them loads them, unless they are there already.
        if (widget.isChosen || _hasAsked || ref.watch(playerGamesProvider(account).exists))
          (account: account, state: ref.watch(playerGamesProvider(account))),
    ];
    final onlineGames = [
      for (final (:account, :state) in online)
        for (final game in state.games) (account: account, game: game),
    ];
    final library = ref.watch(groupedGamesProvider(_group));
    final waiting = ref.watch(gameAnalyserProvider.select((it) => it.waiting)).toSet();
    final filter = ref.watch(insightFilterProvider(_group));
    final firstDate = filter.firstDateAt(ref.read(clockProvider)());

    final all = _merge(library, onlineGames, byDate: _group is! OtherGames);
    final shown = all.where((entry) => _isShown(entry, filter, firstDate)).toList();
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

    return PageFrame(
      width: PageWidth.text,
      leading: widget.hasBack
          ? IconButton(
              onPressed: () => context.go('/games'),
              tooltip: l10n.backToPlayers,
              icon: const Icon(Icons.arrow_back),
            )
          : null,
      title: _isNameHidden ? Text(_nameOf(_group, l10n, ref)) : const SizedBox(),
      bottom: _chosen.isEmpty
          ? null
          : _ChosenBar(
              count: _chosen.length,
              onClear: () => setState(_chosen.clear),
              onAnalyse: () => _addChosen([for (final it in onlineGames) it.game]),
            ),
      body: CustomScrollView(
        controller: _scroll,
        slivers: [
          SliverToBoxAdapter(
            child: _Header(
              _group,
              accounts: accounts,
              games: library,
              online: onlineGames,
              onIsUser: (isUser) => _setIsUser(accounts.single, isUser: isUser),
              onRefresh: online.any((it) => it.state.isLoading)
                  ? null
                  : () {
                      for (final (:account, state: _) in online) {
                        unawaited(ref.read(playerGamesProvider(account).notifier).refresh());
                      }
                      setState(() => _hasAsked = true);
                    },
            ),
          ),
          if (all.isNotEmpty)
            SliverToBoxAdapter(
              child: widget.insights(
                // While games are chosen, there is a button for those.
                count: _chosen.isEmpty ? open.length : 0,
                onAnalyse: () => _analyse(open),
              ),
            ),
          if (all.isNotEmpty)
            SliverToBoxAdapter(
              child: _GamesHeader(
                count: shown.length,
                search: all.length >= _minToSearch ? _search : null,
                onSearch: () => setState(() {}),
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
            child: accounts.isEmpty
                ? _End(isEmpty: shown.isEmpty, hasGames: all.isNotEmpty)
                : Column(
                    children: [
                      if (all.isEmpty && online.isEmpty)
                        Padding(
                          padding: const EdgeInsets.all(16),
                          child: FilledButton(
                            onPressed: () => setState(() => _hasAsked = true),
                            child: Text(l10n.getGames),
                          ),
                        ),
                      for (final (:account, :state) in online)
                        _OnlineEnd(
                          account,
                          state,
                          // Said once, whatever the others have.
                          isEmpty: shown.isEmpty && account == accounts.first,
                          namesSite: accounts.length > 1,
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// What the page about [group] is called. The user has a name here too, unlike in [groupNameProvider].
String _nameOf(GameGroup group, AppLocalizations l10n, WidgetRef ref) {
  final row = switch (group) {
    GamesOfPlayer(:final site, :final name) => ref.watch(playersProvider).find(site, name),
    _ => null,
  };
  return row?.name ?? ref.watch(groupNameProvider(group)) ?? l10n.otherGames;
}

/// Who it is, and how strong.
class _Header extends ConsumerWidget {
  const _Header(
    this.group, {
    required this.accounts,
    required this.games,
    required this.online,
    required this.onIsUser,
    required this.onRefresh,
  });

  final GameGroup group;
  final List<GamesOfPlayer> accounts;
  final List<GroupedGame> games;
  final List<({GamesOfPlayer account, OnlineGame game})> online;
  final ValueChanged<bool> onIsUser;

  /// Null while the sites are being asked already.
  final VoidCallback? onRefresh;

  /// The latest rating of an account at each speed.
  String _ratingsOf(GamesOfPlayer account, AppLocalizations l10n) {
    final ratings = <GameSpeed, int>{};
    for (final (account: owner, :game) in online) {
      if (owner != account) continue;
      final side = game.sideOf(account.name);
      // The latest come first.
      if ((game.speed, side == null ? null : game[side].rating) case (
        final speed?,
        final rating?,
      )) {
        ratings.putIfAbsent(speed, () => rating);
      }
    }
    return [
      if (ratings.isNotEmpty && accounts.length > 1) account.site.title,
      for (final speed in GameSpeed.values)
        if (ratings[speed] case final rating?) '${speed.label(l10n)} $rating',
    ].join(' · ');
  }

  Future<void> _join(BuildContext context, WidgetRef ref, GamesOfPlayer player) async {
    final person = await showJoinDialog(context, player);
    if (person != null && context.mounted) context.go(groupLocation(person));
  }

  void _separate(BuildContext context, WidgetRef ref) {
    ref.read(peopleProvider.notifier).separate(accounts);
    context.go('/games');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final player = group is GamesOfPlayer ? accounts.single : null;
    final row = player == null ? null : ref.watch(playersProvider).find(player.site, player.name);
    final whole = player == null ? null : ref.watch(wholePersonProvider(player));
    final path = groupLocation(group);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (accounts.firstOrNull case final account?)
                PlayerIcon(site: account.site, name: account.name, size: 64)
              else
                const AccentIcon(Icons.folder_outlined, accent: Accent.plum, size: 64),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(_nameOf(group, l10n, ref), style: theme.textTheme.headlineSmall),
                    ),
                    Text(
                      [
                        if (accounts.isEmpty) l10n.aboutOtherGames,
                        ...{for (final account in accounts) account.site.title},
                        if (games.isNotEmpty) l10n.keptCount(games.length),
                      ].join(' · '),
                      style: faint,
                    ),
                    for (final account in accounts)
                      if (_ratingsOf(account, l10n) case final ratings when ratings.isNotEmpty)
                        Text(ratings, style: theme.textTheme.titleSmall),
                    if (row != null)
                      FilterChip(
                        label: Text(l10n.thisIsMe),
                        selected: row.isUser,
                        onSelected: onIsUser,
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (accounts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                children: [
                  if (accounts.isNotEmpty) ...[
                    TextButton.icon(
                      onPressed: onRefresh,
                      icon: const Icon(Icons.refresh),
                      label: Text(l10n.refresh),
                    ),
                    TextButton.icon(
                      onPressed: () => context.go('$path/plays'),
                      icon: const Icon(Icons.account_tree_outlined),
                      label: Text(l10n.openingsPlayed),
                    ),
                    TextButton.icon(
                      onPressed: () => context.go('$path/ratings'),
                      icon: const Icon(Icons.show_chart),
                      label: Text(l10n.ratings),
                    ),
                  ],
                  if (group is GamesOfPerson && accounts.isNotEmpty)
                    TextButton.icon(
                      onPressed: () => _separate(context, ref),
                      icon: const Icon(Icons.link_off),
                      label: Text(l10n.separateAccounts),
                    )
                  else if (whole case final GamesOfPerson person)
                    TextButton.icon(
                      onPressed: () => context.go(groupLocation(person)),
                      icon: const Icon(Icons.link),
                      label: Text(l10n.allAccounts),
                    )
                  else if (row != null &&
                      !row.isUser &&
                      ref.watch(possibleAccountsProvider(player!)).isNotEmpty)
                    TextButton.icon(
                      onPressed: () => unawaited(_join(context, ref, player)),
                      icon: const Icon(Icons.link),
                      label: Text(l10n.joinAccounts),
                    ),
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
    required this.toChoose,
    required this.onChooseAll,
  });

  final int count;

  /// Null if there are too few games to search.
  final TextEditingController? search;

  final VoidCallback onSearch;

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
          if (toChoose > 0)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(onPressed: onChooseAll, child: Text(l10n.chooseAll(toChoose))),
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
  const _OnlineEnd(this.player, this.state, {required this.isEmpty, required this.namesSite});

  final GamesOfPlayer player;
  final PlayerGames state;
  final bool isEmpty;

  /// Whether there is another list of games, of another account.
  final bool namesSite;

  Future<void> _correct(BuildContext context, WidgetRef ref) async {
    final claims = ref.read(pendingClaimsProvider.notifier);
    final answer = await showAddPlayerDialog(
      context,
      wrong: player,
      isUser: ref.read(pendingClaimsProvider).contains(player),
    );
    if (answer == null || !context.mounted) return;
    claims.take(player);
    ref.read(addPlayerProvider)(answer.player, isUser: answer.isUser);
    context.go(groupLocation(answer.player));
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
                onPressed: () => unawaited(_correct(context, ref)),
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
              OutlinedButton(
                onPressed: controller.loadOlder,
                child: Text(
                  namesSite ? l10n.loadOlderOf(player.name, player.site.title) : l10n.loadOlder,
                ),
              ),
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

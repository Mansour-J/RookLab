import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/games/add_player_dialog.dart';
import 'package:rooklab/features/games/analyse_card.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/features/games/entry_card.dart';
import 'package:rooklab/features/games/game_filters.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/date_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// What the user searches for in the games of a group, for as long as a page about it is open.
final gameSearchProvider = NotifierProvider.autoDispose.family<GameSearch, String, GameGroup>(
  (_) => GameSearch(),
);

class GameSearch extends Notifier<String> {
  @override
  String build() => '';

  void search(String text) => state = text;
}

/// What has been loaded of an account.
typedef AccountGames = ({GamesOfPlayer account, PlayerGames state});

/// The games of a group, and ways to find some of them.
class GamesTab extends ConsumerStatefulWidget {
  const GamesTab(
    this.group, {
    super.key,
    required this.online,
    required this.locationOf,
    required this.chosen,
    required this.onChosen,
    this.onAsk,
    this.nobody,
  });

  final GameGroup group;

  /// What the sites have said about each account, or will say.
  final List<AccountGames> online;

  /// Where the report on a game is, from which going back leads here.
  final String Function(String id) locationOf;

  /// The keys of the games that the user has chosen. Null while they do not choose any.
  final Set<String>? chosen;

  final ValueChanged<Set<String>?> onChosen;

  /// Gets the games from the sites. Null if they have been asked already.
  final VoidCallback? onAsk;

  /// Takes the place of the games if there are none, and nobody to ask for them.
  final Widget? nobody;

  @override
  ConsumerState<GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends ConsumerState<GamesTab> {
  late final TextEditingController _search;
  final _searchFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _search = TextEditingController(text: ref.read(gameSearchProvider(widget.group)));
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _tell(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _open(PlayerEntry entry) async {
    // On the way back it would bring its keyboard, and scroll to itself.
    _searchFocus.unfocus();
    if (entry.row case final row?) return context.go(widget.locationOf(row.id));
    final ids = await ref.read(analyseEntriesProvider)([entry]);
    if (!mounted) return;
    if (ids case [final id]) {
      context.go(widget.locationOf(id));
    } else {
      _tell(AppLocalizations.of(context).gameNotReadable);
    }
  }

  void _choose(Set<String> chosen) {
    // A message would cover the buttons.
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    SelectionFeedback.give(context);
    widget.onChosen(chosen);
  }

  void _toggle(PlayerEntry entry) {
    final chosen = {...?widget.chosen};
    if (!chosen.remove(entry.key)) chosen.add(entry.key);
    _choose(chosen);
  }

  Future<void> _analyse(List<PlayerEntry> entries) async {
    widget.onChosen(null);
    final kept = entries.where((it) => it.row != null).length;
    final added = await ref.read(analyseEntriesProvider)(entries);
    if (mounted) _tell(AppLocalizations.of(context).gamesBeingAnalysed(kept + added.length));
  }

  void _delete(List<PlayerEntry> entries) {
    widget.onChosen(null);
    final l10n = AppLocalizations.of(context);
    final library = ref.read(gameLibraryProvider.notifier);
    final analyser = ref.read(gameAnalyserProvider.notifier);
    final ids = [for (final entry in entries) ?entry.row?.id];
    ids.forEach(analyser.cancel);
    final deleted = [for (final id in ids) ?library.delete(id)];
    if (deleted.isEmpty) return;
    final count = ref.read(countProvider);
    count(Event.itemRemove(Item.game));
    showWithUndo(
      context,
      l10n.gamesDeleted(deleted.length),
      label: l10n.undo,
      onUndo: () {
        deleted.forEach(library.restore);
        count(Event.changeUndo(Item.game));
      },
    );
  }

  /// A phone held sideways, which has room beside the games but not above them. By the size of the window, so that
  /// nothing changes when a keyboard opens.
  static bool _isLow(BuildContext context) => MediaQuery.sizeOf(context).height < 500;

  @override
  Widget build(BuildContext context) {
    final GamesTab(:group, :online, :chosen, :onAsk, :nobody) = widget;
    final l10n = AppLocalizations.of(context);
    final filter = ref.watch(insightFilterProvider(group));
    final now = ref.read(clockProvider)();
    final firstDate = filter.firstDateAt(now);
    final search = ref.watch(gameSearchProvider(group));
    ref.listen(gameSearchProvider(group), (_, text) {
      // The same player can be on the page below this one.
      if (_search.text != text) _search.text = text;
    });
    final all = ref.watch(playerEntriesProvider(group));
    final shown = [
      for (final entry in all)
        if ((!filter.isActive || entry.isLetThroughBy(filter, firstDate: firstDate)) &&
            entry.matches(search))
          entry,
    ];
    final mistakes = {
      for (final game in ref.watch(insightGamesProvider(group)).games)
        game.row.id: game.facts.mistakes.length,
    };
    final waiting = ref.watch(gameAnalyserProvider.select((it) => it.waiting)).toSet();

    final tools = [
      if (all.isNotEmpty)
        _Search(
          _search,
          focusNode: _searchFocus,
          onSearch: ref.read(gameSearchProvider(group).notifier).search,
          filter: GameFilterButton(group),
        ),
      GameFilterChips(group, padding: const EdgeInsets.only(top: 8)),
      for (final (:account, :state) in online)
        // Without games, it takes their place.
        if (state.problem != null && !state.isAboutOlder && all.isNotEmpty)
          _Problem(account, state),
      if (chosen == null)
        AnalyseCard(shown)
      else if (shown.where((it) => !chosen.contains(it.key)).length case final others)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: others == 0 ? null : () => _choose({for (final entry in shown) entry.key}),
            child: Text(l10n.chooseAll(shown.length)),
          ),
        ),
    ];

    final items = _byDay(shown, l10n, now);
    final list = [
      SliverList.builder(
        itemCount: items.length,
        itemBuilder: (context, index) => switch (items[index]) {
          (day: final day?, entry: _) => _Day(day),
          (day: _, :final entry) => EntryCard(
            entry!,
            key: ValueKey(entry.key),
            mistakes: mistakes[entry.row?.id],
            hasDate: group is OtherGames,
            isChosen: chosen?.contains(entry.key),
            onTap: () => chosen == null ? unawaited(_open(entry)) : _toggle(entry),
            onLongPress: chosen == null ? () => _toggle(entry) : null,
          ),
        },
      ),
      SliverToBoxAdapter(
        child: all.isEmpty && nobody != null
            ? Padding(padding: const EdgeInsets.all(24), child: nobody)
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  children: [
                    if (shown.isEmpty && (all.isNotEmpty || group is OtherGames))
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          all.isEmpty ? l10n.noOtherGames : l10n.nothingFound,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (all.isEmpty && onAsk != null)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: FilledButton(onPressed: onAsk, child: Text(l10n.getGames)),
                      ),
                    for (final (:account, :state) in online)
                      _End(account, state, hasGames: all.isNotEmpty, namesSite: online.length > 1),
                  ],
                ),
              ),
      ),
    ];

    final bar = chosen == null
        ? null
        : _barFor([
            for (final it in all)
              if (chosen.contains(it.key)) it,
          ], waiting);
    return LayoutBuilder(
      builder: (context, constraints) {
        final isBeside =
            _isLow(context) &&
            all.isNotEmpty &&
            columnsIn(context, constraints.maxWidth, minWidth: 340) == 2;
        const toolsPadding = EdgeInsets.fromLTRB(16, 12, 16, 4);
        return Column(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isBeside)
                    Expanded(
                      flex: 4,
                      child: SingleChildScrollView(
                        padding: toolsPadding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: tools,
                        ),
                      ),
                    ),
                  Expanded(
                    // The games stay where they were when a phone is turned.
                    key: const ValueKey('games'),
                    flex: 5,
                    child: CustomScrollView(
                      key: const PageStorageKey('games'),
                      slivers: [
                        if (!isBeside)
                          SliverPadding(
                            padding: toolsPadding,
                            sliver: SliverToBoxAdapter(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: tools,
                              ),
                            ),
                          ),
                        ...list,
                      ],
                    ),
                  ),
                ],
              ),
            ),
            ?bar,
          ],
        );
      },
    );
  }

  /// What can be done with the [entries] that are chosen.
  Widget _barFor(List<PlayerEntry> entries, Set<String> waiting) {
    final open = openAmong(entries, waiting);
    return _ChosenBar(
      count: entries.length,
      onClear: () => widget.onChosen(null),
      onAnalyse: open.isEmpty ? null : () => unawaited(_analyse(open)),
      onDelete: entries.any((it) => it.row != null) ? () => _delete(entries) : null,
    );
  }

  /// The games with the days on which they were played. The other games are not in the order of their days, and each
  /// says when it was.
  List<({String? day, PlayerEntry? entry})> _byDay(
    List<PlayerEntry> entries,
    AppLocalizations l10n,
    DateTime now,
  ) {
    if (widget.group is OtherGames) {
      return [for (final entry in entries) (day: null, entry: entry)];
    }
    final items = <({String? day, PlayerEntry? entry})>[];
    String? date;
    String? day;
    for (final entry in entries) {
      if (entry.date != date) {
        date = entry.date;
        final next = dateInWords(l10n, date, now: now) ?? l10n.unknownDay;
        if (next != day) items.add((day: day = next, entry: null));
      }
      items.add((day: null, entry: entry));
    }
    return items;
  }
}

class _Search extends StatelessWidget {
  const _Search(
    this.controller, {
    required this.focusNode,
    required this.onSearch,
    required this.filter,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onSearch;
  final Widget filter;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final field = TextField(
        controller: controller,
        focusNode: focusNode,
        onChanged: onSearch,
        decoration: InputDecoration(
          hintText: AppLocalizations.of(context).searchPlayers,
          prefixIcon: const Icon(Icons.search),
        ),
      );
      // Large text needs a line for each.
      return columnsIn(context, constraints.maxWidth, minWidth: 120) == 1
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [field, const SizedBox(height: 8), filter],
            )
          : IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: field),
                  const SizedBox(width: 8),
                  filter,
                ],
              ),
            );
    },
  );
}

/// The day on which the games below it were played.
class _Day extends StatelessWidget {
  const _Day(this.day);

  final String day;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
    child: Semantics(header: true, child: Text(day, style: Theme.of(context).textTheme.titleSmall)),
  );
}

/// What can be done with the games that the user has chosen.
class _ChosenBar extends StatelessWidget {
  const _ChosenBar({
    required this.count,
    required this.onClear,
    required this.onAnalyse,
    required this.onDelete,
  });

  final int count;
  final VoidCallback onClear;

  /// Null if there is nothing to analyse, or to delete.
  final VoidCallback? onAnalyse;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
          child: Row(
            children: [
              IconButton(
                onPressed: onClear,
                tooltip: l10n.chooseNone,
                icon: const Icon(Icons.close),
              ),
              Expanded(
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Semantics(liveRegion: true, child: Text(l10n.chosenCount(count))),
                    if (count > 0)
                      Wrap(
                        spacing: 4,
                        children: [
                          TextButton(onPressed: onDelete, child: Text(l10n.deleteGame)),
                          FilledButton(onPressed: onAnalyse, child: Text(l10n.analyse)),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Why a site has not said what it was asked for, and what to do.
class _Problem extends ConsumerWidget {
  const _Problem(this.player, this.state);

  final GamesOfPlayer player;
  final PlayerGames state;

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
    final problem = state.problem!;
    return Column(
      children: [
        Notice.error(problem.explain(l10n, player)),
        const SizedBox(height: 12),
        if (problem == OnlineProblem.noSuchPlayer)
          FilledButton(
            onPressed: () => unawaited(_correct(context, ref)),
            child: Text(l10n.changeName),
          )
        else
          FilledButton(
            onPressed: state.isAboutOlder ? controller.loadOlder : controller.refresh,
            child: Text(l10n.tryAgain),
          ),
      ],
    );
  }
}

/// Below the games: older ones, and what went wrong.
class _End extends ConsumerWidget {
  const _End(this.player, this.state, {required this.hasGames, required this.namesSite});

  final GamesOfPlayer player;
  final PlayerGames state;

  /// Whether there are games above it, of this account or another.
  final bool hasGames;

  /// Whether there is another list of games, of another account.
  final bool namesSite;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        children: [
          // With games, the button for new ones says that it is asking.
          if (state.isLoading && (state.isAboutOlder || !hasGames)) ...[
            const SizedBox(height: 16),
            const SizedBox.square(dimension: 28, child: CircularProgressIndicator()),
            const SizedBox(height: 12),
            Text(l10n.loadingGames(player.site.title)),
          ] else if (state.problem != null && (state.isAboutOlder || !hasGames))
            _Problem(player, state)
          else if (state.hasLoaded && !hasGames)
            Padding(padding: const EdgeInsets.all(16), child: Text(l10n.noOnlineGames))
          else if (state.next != null && !state.isLoading)
            OutlinedButton(
              onPressed: ref.read(playerGamesProvider(player).notifier).loadOlder,
              child: Text(
                namesSite ? l10n.loadOlderOf(player.name, player.site.title) : l10n.loadOlder,
              ),
            ),
        ],
      ),
    );
  }
}

extension OnlineProblemWords on OnlineProblem {
  String explain(AppLocalizations l10n, GamesOfPlayer player) => switch (this) {
    OnlineProblem.noSuchPlayer => l10n.noSuchPlayer(player.name, player.site.title),
    OnlineProblem.notConnected => l10n.notConnected(player.site.title),
    OnlineProblem.tooManyRequests => l10n.tooManyRequests(player.site.title),
    OnlineProblem.siteFailed => l10n.siteFailed(player.site.title),
  };
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/games/analyse_card.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/features/games/game_filters.dart';
import 'package:rooklab/features/games/games_tab.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/join_dialog.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/ratings_tab.dart';
import 'package:rooklab/features/games/who_are_you.dart';
import 'package:rooklab/insights/insights_provider.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// What the games say, with the pages of the topics below [path]. The filter is the same as that of the games. While
/// there is nothing to say yet, [analyse] offers to do something about it.
typedef InsightsBuilder = Widget Function({
  required String path,
  required Widget filterButton,
  required Widget filterChips,
  required Widget analyse,
});

/// The openings that were played, in the games that [filter] lets through.
typedef OpeningsBuilder = Widget Function({required Widget filter});

/// A player, or somebody with several accounts, or the user: their games, what these say, the openings, and the ratings.
/// The games that belong to nobody have such a page too.
///
/// Each tab has an address of its own, and the router tells which is open. They are next to each other, so going back
/// leaves the player.
class PlayerScreen extends ConsumerStatefulWidget {
  PlayerScreen(
    this.group, {
    this.tab = PlayerTab.games,
    required this.location,
    this.parent,
    this.isChosen = true,
    required this.insights,
    required this.openings,
  }) : super(key: ValueKey(group));

  final GameGroup group;
  final PlayerTab tab;

  /// The address of the page, without that of the tab. The user has more than one page about their games.
  final String location;

  /// Where going back leads. Null if the players are beside it.
  final String? parent;

  /// Whether the user has opened it. In a wide window it also stands beside the players by itself. Then it
  /// asks no site for anything, because the user did not ask either.
  final bool isChosen;

  /// The games do not know the features that have these. The app brings them together.
  final InsightsBuilder insights;
  final OpeningsBuilder openings;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

/// Where the tabs of a player have been scrolled to. In a wide window, choosing a tab of the player who is there by
/// itself opens a page about them, and that goes on where this one was.
final _scrolledProvider = Provider.autoDispose.family<PageStorageBucket, GameGroup>(
  (ref, _) => PageStorageBucket(),
);

class _PlayerScreenState extends ConsumerState<PlayerScreen> with TickerProviderStateMixin {
  late List<PlayerTab> _tabs;
  late TabController _controller;

  /// Whether the user has asked for the games on a page that opened by itself.
  bool _hasAsked = false;

  /// See [GamesTab.chosen].
  Set<String>? _chosen;

  GameGroup get _group => widget.group;

  /// Those that make sense. Only the sites know ratings.
  List<PlayerTab> _tabsOf(List<GamesOfPlayer> accounts) => [
    for (final tab in PlayerTab.values)
      if (tab != PlayerTab.ratings || accounts.isNotEmpty) tab,
  ];

  /// An address can lead to a tab that is not there.
  PlayerTab get _tab => _tabs.contains(widget.tab) ? widget.tab : _tabs.first;

  @override
  void initState() {
    super.initState();
    _tabs = _tabsOf(ref.read(accountsProvider(_group)));
    _controller = _newController();
    // Whoever plays on a site can change while the page is open.
    ref.listenManual(accountsProvider(_group), (_, accounts) {
      final tabs = _tabsOf(accounts);
      if (tabs.length == _tabs.length) return;
      final old = _controller;
      setState(() {
        _tabs = tabs;
        _controller = _newController();
      });
      // The tabs still listen to it until they are built again.
      WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    });
  }

  TabController _newController() =>
      TabController(length: _tabs.length, initialIndex: _tabs.indexOf(_tab), vsync: this)
        ..addListener(_onTab);

  /// The user has chosen a tab, or swiped to it.
  void _onTab() {
    final tab = _tabs[_controller.index];
    if (tab != _tab) _show(tab);
  }

  void _show(PlayerTab tab) => context.go('${widget.location}${tab.pathFor(_group)}');

  @override
  void didUpdateWidget(PlayerScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    final index = _tabs.indexOf(_tab);
    if (_controller.index != index) _controller.index = index;
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _ask() {
    ref.read(lookForGamesProvider)(_group);
    setState(() => _hasAsked = true);
  }

  void _chooseGames() {
    setState(() => _chosen = const {});
    if (_tab != PlayerTab.games) _show(PlayerTab.games);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final accounts = ref.watch(accountsProvider(_group));
    final online = <AccountGames>[
      for (final account in accounts)
        // Watching them loads them, unless they are there already.
        if (widget.isChosen || _hasAsked || ref.watch(playerGamesProvider(account).exists))
          (account: account, state: ref.watch(playerGamesProvider(account))),
    ];
    for (final (:account, state: _) in online) {
      ref.listen(playerGamesProvider(account).select((it) => it.problem), (_, problem) {
        // The games say it themselves.
        if (problem == null || _tab == PlayerTab.games) return;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(problem.explain(l10n, account))));
      });
    }
    final hasGames = ref.watch(playerEntriesProvider(_group).select((it) => it.isNotEmpty));
    final onAsk = accounts.isEmpty || online.isNotEmpty ? null : _ask;
    final isLoading = online.any((it) => it.state.isLoading);
    // Nobody has said yet who the user is.
    final nobody = _group is UserGames && accounts.isEmpty && !hasGames ? const WhoAreYou() : null;

    return PageStorage(
      bucket: ref.watch(_scrolledProvider(_group)),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // With large text there is no room for it beside the name.
          final hasButton = columnsIn(context, constraints.maxWidth, minWidth: 170) > 1;
          return PageFrame(
            leading: widget.parent == null
                ? null
                : IconButton(
                    onPressed: () => context.go(widget.parent!),
                    tooltip: widget.parent == '/games' ? l10n.backToPlayers : l10n.back,
                    icon: const Icon(Icons.arrow_back),
                  ),
            title: _Title(_group),
            actions: [
              if (accounts.isNotEmpty)
                _NewGames(isLoading: isLoading, onPressed: hasButton ? _ask : null),
              _Menu(
                _group,
                accounts: accounts,
                onAsk: accounts.isEmpty || hasButton || isLoading ? null : _ask,
                onChooseGames: hasGames ? _chooseGames : null,
              ),
            ],
            top: _tabBar(context, constraints.maxWidth),
            body: TabBarView(
              controller: _controller,
              // A swipe on the board is for the moves, and one beside it would be a trap.
              physics: _tab == PlayerTab.openings ? const NeverScrollableScrollPhysics() : null,
              children: [
                for (final tab in _tabs)
                  _Page(
                    isOpen: tab == _tab,
                    child: switch (tab) {
                      PlayerTab.games => GamesTab(
                        _group,
                        online: online,
                        locationOf: (id) => gameLocation(
                          id,
                          from: '${widget.location}${PlayerTab.games.pathFor(_group)}',
                        ),
                        chosen: _chosen,
                        onChosen: (chosen) => setState(() => _chosen = chosen),
                        onAsk: onAsk,
                        nobody: nobody,
                      ),
                      PlayerTab.insights => widget.insights(
                        path: '${widget.location}${PlayerTab.insights.pathFor(_group)}',
                        filterButton: GameFilterButton(_group),
                        filterChips: GameFilterChips(_group),
                        analyse:
                            nobody ??
                            (onAsk == null || hasGames
                                ? _AnalyseFiltered(_group)
                                : FilledButton(onPressed: onAsk, child: Text(l10n.getGames))),
                      ),
                      PlayerTab.openings => widget.openings(filter: _OpeningFilter(_group)),
                      PlayerTab.ratings => RatingsTab(_group),
                    },
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  /// All tabs side by side, each as wide as the others. With large text they need more room than there is, and scroll.
  PreferredSizeWidget _tabBar(BuildContext context, double width) {
    final l10n = AppLocalizations.of(context);
    final fits = columnsIn(context, width, minWidth: 80, max: _tabs.length) == _tabs.length;
    return TabBar(
      controller: _controller,
      isScrollable: !fits,
      tabAlignment: fits ? TabAlignment.fill : TabAlignment.start,
      indicatorSize: TabBarIndicatorSize.tab,
      labelPadding: EdgeInsets.symmetric(horizontal: fits ? 4 : 16),
      tabs: [
        for (final tab in _tabs)
          Tab(
            text: switch (tab) {
              PlayerTab.games => l10n.destinationGames,
              PlayerTab.insights => l10n.insightsTab,
              PlayerTab.openings => l10n.openingsTitle,
              PlayerTab.ratings => l10n.ratings,
            },
          ),
      ],
    );
  }
}

/// Stays as it is while another tab is open. The keys of the keyboard are for the one that is.
class _Page extends StatefulWidget {
  const _Page({required this.isOpen, required this.child});

  final bool isOpen;
  final Widget child;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TickerMode(
      enabled: widget.isOpen,
      child: ExcludeFocus(
        excluding: !widget.isOpen,
        // Scrolls nowhere, but is as wide as the tab. Bringing something into sight goes on to every list around it.
        // Without this, the tabs would put what stands in the right half at the left edge, and that is in the next tab.
        child: CustomScrollView(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          slivers: [SliverFillRemaining(child: widget.child)],
        ),
      ),
    );
  }
}

/// Offers to analyse the games that the filter lets through. If there are none left, the user is led to more of theirs.
class _AnalyseFiltered extends ConsumerWidget {
  const _AnalyseFiltered(this.group);

  final GameGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filter = ref.watch(insightFilterProvider(group));
    final firstDate = filter.firstDateAt(ref.read(clockProvider)());
    final entries = [
      for (final entry in ref.watch(playerEntriesProvider(group)))
        if (entry.isLetThroughBy(filter, firstDate: firstDate)) entry,
    ];
    return group is UserGames && openAmong(entries, const {}).isEmpty
        ? const WhoAreYou()
        : AnalyseCard(entries, padding: EdgeInsets.zero);
  }
}

/// The page about the openings chooses the side itself, and shows all results.
class _OpeningFilter extends StatelessWidget {
  const _OpeningFilter(this.group);

  final GameGroup group;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
    child: Wrap(
      spacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        GameFilterButton(group, isWhole: false),
        GameFilterChips(group, isWhole: false, padding: EdgeInsets.zero),
      ],
    ),
  );
}

/// Who it is, and how strong.
class _Title extends ConsumerWidget {
  const _Title(this.group);

  final GameGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final row = switch (group) {
      GamesOfPlayer(:final site, :final name) => ref.watch(playersProvider).find(site, name),
      _ => null,
    };
    final name = switch (group) {
      UserGames() => l10n.groupYourGames,
      OtherGames() => l10n.otherGames,
      // The user has a name here too, unlike in [groupNameProvider].
      _ => row?.name ?? ref.watch(groupNameProvider(group)) ?? '',
    };
    final ratings = ref.watch(currentRatingsProvider(group));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(
          [
            if (group is OtherGames) l10n.aboutOtherGames,
            if (row?.isUser ?? false) l10n.you,
            for (final account in ref.watch(accountsProvider(group))) ...[
              account.site.title,
              for (final (account: owner, :speed, :rating) in ratings)
                if (owner == account) '${speed.label(l10n)} $rating',
            ],
          ].join(' · '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

/// Asks the sites for new games, and shows that it does.
class _NewGames extends StatelessWidget {
  const _NewGames({required this.isLoading, required this.onPressed});

  final bool isLoading;

  /// Null if it is in the menu instead.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    const progress = SizedBox.square(
      dimension: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    if (onPressed == null) return isLoading ? progress : const SizedBox();
    return TextButton.icon(
      onPressed: isLoading ? null : onPressed,
      icon: isLoading ? progress : const Icon(Icons.refresh),
      label: Text(AppLocalizations.of(context).newGames),
    );
  }
}

/// What is done once with a player, or not often.
class _Menu extends ConsumerWidget {
  const _Menu(
    this.group, {
    required this.accounts,
    required this.onAsk,
    required this.onChooseGames,
  });

  final GameGroup group;
  final List<GamesOfPlayer> accounts;

  /// Looks for new games. Null if there is a button for that, or nobody to ask.
  final VoidCallback? onAsk;

  /// Null if there are no games.
  final VoidCallback? onChooseGames;

  Future<void> _join(BuildContext context, GamesOfPlayer player) async {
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
    final player = group is GamesOfPlayer ? accounts.single : null;
    final row = player == null ? null : ref.watch(playersProvider).find(player.site, player.name);
    final whole = player == null ? null : ref.watch(wholePersonProvider(player));
    return MenuAnchor(
      menuChildren: [
        for (final (icon, label, onPressed) in [
          if (onAsk != null) (Icons.refresh, l10n.refresh, onAsk),
          (Icons.checklist, l10n.chooseGames, onChooseGames),
          if (group is GamesOfPerson)
            (Icons.link_off, l10n.separateAccounts, () => _separate(context, ref))
          else if (whole case final GamesOfPerson person)
            (Icons.link, l10n.allAccounts, () => context.go(groupLocation(person)))
          else if (row != null &&
              !row.isUser &&
              ref.watch(possibleAccountsProvider(player!)).isNotEmpty)
            (Icons.link, l10n.joinAccounts, () => unawaited(_join(context, player))),
        ])
          AsButton(
            child: MenuItemButton(
              onPressed: onPressed,
              leadingIcon: Icon(icon),
              child: Text(label),
            ),
          ),
        if (row != null)
          AsButton(
            child: CheckboxMenuButton(
              value: row.isUser,
              onChanged: (isUser) {
                ref.read(claimPlayerProvider)(player!, isUser: isUser ?? false);
                SelectionFeedback.give(context);
              },
              child: Text(l10n.thisIsMe),
            ),
          ),
      ],
      builder: (context, menu, _) => IconButton(
        onPressed: () => menu.isOpen ? menu.close() : menu.open(),
        tooltip: l10n.moreActions,
        icon: const Icon(Icons.more_vert),
      ),
    );
  }
}

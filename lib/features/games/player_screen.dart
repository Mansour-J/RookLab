import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_speed.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/games/game_card.dart';
import 'package:rooklab/features/games/games_screen.dart';
import 'package:rooklab/features/games/player_games.dart';
import 'package:rooklab/features/games/players_screen.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';

/// The games of a player on one of the sites, to choose those to analyse.
class PlayerScreen extends ConsumerStatefulWidget {
  PlayerScreen(this.player) : super(key: ValueKey(player));

  final PlayerId player;

  @override
  ConsumerState<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends ConsumerState<PlayerScreen> {
  GameSpeed? _speed;
  GameOutcome? _outcome;
  Side? _side;

  /// The links of the games that the user has chosen.
  final _chosen = <String>{};

  PlayerId get _player => widget.player;

  bool _isShown(OnlineGame game) {
    final side = game.sideOf(_player.name);
    return (_speed == null || game.speed == _speed) &&
        (_side == null || side == _side) &&
        (_outcome == null || GameOutcome.of(game.result, side) == _outcome);
  }

  /// Puts [games] into the library and analyses them. Returns their identifiers there.
  ///
  /// A month can have a thousand games, so this lets the app draw a frame now and then. It goes on when
  /// the user leaves the page in the meantime.
  Future<List<String>> _add(List<OnlineGame> games) async {
    final library = ref.read(gameLibraryProvider.notifier);
    final analyser = ref.read(gameAnalyserProvider.notifier);
    final isUser = ref.read(playersProvider).find(_player.site, _player.name)?.isUser ?? false;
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
      final added = library.add(readable, matchLinks: true, userName: isUser ? _player.name : null);
      ids.addAll(added.map((it) => it.id));
    }
    analyser.analyse([
      for (final id in ids)
        if (!library.row(id)!.isAnalysed) id,
    ]);
    return ids;
  }

  Future<void> _open(OnlineGame game) async {
    final ids = await _add([game]);
    if (!mounted) return;
    if (ids case [final id]) {
      context.go(gameLocation(id));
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
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final router = GoRouter.of(context);
    _tell(
      l10n.gamesBeingAnalysed(ids.length),
      action: SnackBarAction(label: l10n.destinationGames, onPressed: () => router.go('/games')),
    );
  }

  void _tell(String text, {SnackBarAction? action}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action, persist: false));

  void _setIsUser({required bool isUser}) {
    ref.read(playersProvider.notifier).setIsUser(_player.site, _player.name, isUser: isUser);
    if (isUser) {
      ref.read(gameLibraryProvider.notifier).setUser(_player.name, linkStart: _player.site.address);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(playerGamesProvider(_player));
    final controller = ref.read(playerGamesProvider(_player).notifier);
    final row = ref.watch(playersProvider).find(_player.site, _player.name);
    final inLibrary = {for (final game in ref.watch(gameLibraryProvider)) ?game.link: game.id};
    final shown = state.games.where(_isShown).toList();
    final open = [
      for (final game in shown)
        if (!inLibrary.containsKey(game.link)) game.link,
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go('/games/players'),
          tooltip: l10n.backToPlayers,
          icon: const Icon(Icons.arrow_back),
        ),
        titleSpacing: 0,
        title: Row(
          children: [
            SiteIcon(_player.site, size: 32),
            const SizedBox(width: 10),
            Flexible(child: Text(row?.name ?? _player.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
        actions: [
          IconButton(
            onPressed: state.isLoading ? null : controller.refresh,
            tooltip: l10n.refresh,
            icon: const Icon(Icons.refresh),
          ),
          const SizedBox(width: 4),
        ],
      ),
      bottomNavigationBar: _chosen.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => setState(_chosen.clear),
                      tooltip: l10n.chooseNone,
                      icon: const Icon(Icons.close),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: () => _addChosen(state.games),
                        icon: const Icon(Icons.query_stats),
                        label: Text(l10n.analyseCount(_chosen.length)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: CustomScrollView(
            slivers: [
              if (row != null)
                SliverToBoxAdapter(
                  child: SwitchTile(
                    title: Text(l10n.thisIsMe),
                    value: row.isUser,
                    onChanged: (isUser) => _setIsUser(isUser: isUser),
                  ),
                ),
              if (state.games.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _Filter<GameSpeed>(
                          label: l10n.anySpeed,
                          values: {for (final speed in GameSpeed.values) speed: speed.label(l10n)},
                          selected: _speed,
                          onSelected: (speed) => setState(() => _speed = speed),
                        ),
                        _Filter<GameOutcome>(
                          label: l10n.anyOutcome,
                          values: {
                            for (final outcome in GameOutcome.values) outcome: outcome.label(l10n),
                          },
                          selected: _outcome,
                          onSelected: (outcome) => setState(() => _outcome = outcome),
                        ),
                        _Filter<Side>(
                          label: l10n.anySide,
                          values: {Side.white: l10n.white, Side.black: l10n.black},
                          selected: _side,
                          onSelected: (side) => setState(() => _side = side),
                        ),
                        if (open.isNotEmpty)
                          TextButton(
                            onPressed: () => setState(() => _chosen.addAll(open)),
                            child: Text(l10n.chooseAll(open.length)),
                          ),
                      ],
                    ),
                  ),
                ),
              SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (context, index) {
                  final game = shown[index];
                  final id = inLibrary[game.link];
                  return _OnlineCard(
                    game,
                    side: game.sideOf(_player.name),
                    isInLibrary: id != null,
                    isChosen: _chosen.contains(game.link),
                    onOpen: () => id == null ? _open(game) : context.go(gameLocation(id)),
                    onChosen: (isChosen) {
                      // A notice would cover the button that appears.
                      ScaffoldMessenger.of(context).hideCurrentSnackBar();
                      setState(() => isChosen ? _chosen.add(game.link) : _chosen.remove(game.link));
                    },
                  );
                },
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Column(
                    children: [
                      if (state.isLoading) ...[
                        const SizedBox(height: 16),
                        const SizedBox.square(dimension: 28, child: CircularProgressIndicator()),
                        const SizedBox(height: 12),
                        Text(l10n.loadingGames(_player.site.title)),
                      ] else ...[
                        if (state.problem case final problem?) ...[
                          Notice.error(problem.explain(l10n, _player)),
                          const SizedBox(height: 12),
                          if (problem != OnlineProblem.noSuchPlayer)
                            FilledButton(
                              onPressed: state.hasLoaded && state.next != null
                                  ? controller.loadOlder
                                  : controller.refresh,
                              child: Text(l10n.tryAgain),
                            ),
                        ] else ...[
                          if (shown.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                state.games.isEmpty ? l10n.noOnlineGames : l10n.nothingFound,
                              ),
                            ),
                          if (state.next != null)
                            OutlinedButton(
                              onPressed: controller.loadOlder,
                              child: Text(l10n.loadOlder),
                            ),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OnlineCard extends StatelessWidget {
  const _OnlineCard(
    this.game, {
    required this.side,
    required this.isInLibrary,
    required this.isChosen,
    required this.onOpen,
    required this.onChosen,
  });

  final OnlineGame game;
  final Side? side;
  final bool isInLibrary;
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
      trailing: isInLibrary
          ? Padding(
              padding: const EdgeInsets.all(12),
              child: Icon(
                Icons.inventory_2_outlined,
                color: Theme.of(context).colorScheme.primary,
                semanticLabel: l10n.inYourGames,
              ),
            )
          : Checkbox(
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

/// A button with a menu, to show only some of the games.
class _Filter<T> extends StatelessWidget {
  const _Filter({
    required this.label,
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  /// For when everything is shown.
  final String label;

  final Map<T, String> values;
  final T? selected;
  final ValueChanged<T?> onSelected;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final (value, text) in [
        (null, label),
        for (final MapEntry(:key, :value) in values.entries) (key, value),
      ])
        MenuItemButton(
          onPressed: () {
            onSelected(value);
            SelectionFeedback.give(context);
          },
          trailingIcon: value == selected ? const Icon(Icons.check) : null,
          child: Text(text),
        ),
    ],
    builder: (context, menu, _) => FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(values[selected] ?? label)),
          const Icon(Icons.arrow_drop_down, size: 18),
        ],
      ),
      selected: selected != null,
      showCheckmark: false,
      onSelected: (_) => menu.isOpen ? menu.close() : menu.open(),
    ),
  );
}

extension on OnlineProblem {
  String explain(AppLocalizations l10n, PlayerId player) => switch (this) {
    OnlineProblem.noSuchPlayer => l10n.noSuchPlayer(player.name, player.site.title),
    OnlineProblem.notConnected => l10n.notConnected(player.site.title),
    OnlineProblem.tooManyRequests => l10n.tooManyRequests(player.site.title),
    OnlineProblem.siteFailed => l10n.siteFailed(player.site.title),
  };
}

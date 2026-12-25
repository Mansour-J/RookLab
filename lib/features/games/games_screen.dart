import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/features/games/import_dialog.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/game_table.dart';

/// The page with the report on a game.
String gameLocation(String id) => '/games/$id';

/// The games that the user keeps.
class GamesScreen extends ConsumerStatefulWidget {
  const GamesScreen({super.key});

  @override
  ConsumerState<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends ConsumerState<GamesScreen> {
  final _search = TextEditingController();

  /// With fewer games, looking is faster than searching.
  static const _minToSearch = 8;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _import() async {
    final games = await showImportDialog(context);
    if (games == null || !mounted) return;
    final added = ref.read(gameLibraryProvider.notifier).add(games);
    if (added case [(:final id, isNew: _)]) {
      // Whoever imports one game wants to know about that game.
      if (!ref.read(gameLibraryProvider.notifier).row(id)!.isAnalysed) {
        ref.read(gameAnalyserProvider.notifier).analyse([id]);
      }
      context.go(gameLocation(id));
      return;
    }
    final l10n = AppLocalizations.of(context);
    final newGames = added.where((it) => it.isNew).length;
    final others = added.length - newGames;
    _tell([l10n.gamesImported(newGames), if (others > 0) l10n.alreadyThere(others)].join('. '));
  }

  void _delete(GameRow game) {
    final l10n = AppLocalizations.of(context);
    final library = ref.read(gameLibraryProvider.notifier);
    ref.read(gameAnalyserProvider.notifier).cancel(game.id);
    final deleted = library.delete(game.id);
    if (deleted == null) return;
    _tell(
      l10n.gameDeleted,
      action: SnackBarAction(label: l10n.undo, onPressed: () => library.restore(deleted)),
    );
  }

  void _tell(String text, {SnackBarAction? action}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), action: action, persist: false));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final all = ref.watch(gameLibraryProvider);
    final isTemporary = ref.watch(isDatabaseTemporaryProvider);
    if (all.isEmpty) {
      return Scaffold(
        body: _NoGames(isTemporary: isTemporary, onImport: _import),
      );
    }

    final words = _search.text.toLowerCase().split(' ');
    final games = all.where((game) {
      final text = [?game.white, ?game.black, ?game.event].join(' ').toLowerCase();
      return words.every(text.contains);
    }).toList();
    final open = [
      for (final game in games)
        if (!game.isAnalysed) game.id,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.destinationGames),
        actions: [
          if (open.length > 1)
            IconButton(
              onPressed: () => ref.read(gameAnalyserProvider.notifier).analyse(open),
              tooltip: l10n.analyseAll,
              icon: const Icon(Icons.query_stats),
            ),
          IconButton(onPressed: _import, tooltip: l10n.importGames, icon: const Icon(Icons.add)),
          const SizedBox(width: 4),
        ],
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: CustomScrollView(
            slivers: [
              if (isTemporary)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(child: Notice.error(l10n.gamesNotOpened)),
                ),
              if (all.length >= _minToSearch)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  sliver: SliverToBoxAdapter(
                    child: TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: l10n.searchPlayers,
                        prefixIcon: const Icon(Icons.search),
                      ),
                    ),
                  ),
                ),
              if (games.isEmpty)
                SliverToBoxAdapter(
                  child: Padding(padding: const EdgeInsets.all(24), child: Text(l10n.nothingFound)),
                ),
              SliverList.separated(
                itemCount: games.length,
                separatorBuilder: (_, _) => const Divider(indent: 16, endIndent: 16),
                itemBuilder: (context, index) =>
                    _GameTile(games[index], onDelete: () => _delete(games[index])),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoGames extends StatelessWidget {
  const _NoGames({required this.isTemporary, required this.onImport});

  /// Whether there may be games that could not be opened.
  final bool isTemporary;

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              children: [
                Icon(Icons.query_stats, size: 48, color: theme.colorScheme.primary),
                const SizedBox(height: 16),
                Text(l10n.noGames, style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
                const SizedBox(height: 8),
                Text(
                  l10n.explainNoGames,
                  style: theme.textTheme.bodyLarge?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  textAlign: TextAlign.center,
                ),
                if (isTemporary) Notice.error(l10n.gamesNotOpened),
                const SizedBox(height: 24),
                FilledButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.add),
                  label: Text(l10n.importGames),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GameTile extends ConsumerWidget {
  const _GameTile(this.game, {required this.onDelete});

  final GameRow game;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final progress = ref.watch(gameAnalyserProvider.select((it) => it.progressOf(game.id)));
    final occasion = {'Event': ?game.event, 'Date': ?game.date}.occasion;
    // A move of each side counts as one, as players do.
    final moves = l10n.numberOfMoves((game.moves + 1) ~/ 2);

    return Row(
      children: [
        Expanded(
          child: MergeSemantics(
            child: InkWell(
              onTap: () => context.go(gameLocation(game.id)),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 8, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final side in const [Side.white, Side.black]) _Player(game, side),
                    const SizedBox(height: 4),
                    Text([?occasion, moves].join(', '), style: faint),
                    if (progress != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        progress == 0
                            ? l10n.waitingForEngine
                            : l10n.analysingGame((progress * 100).floor()),
                        style: faint,
                      ),
                      const SizedBox(height: 4),
                      ExcludeSemantics(child: LinearProgressIndicator(value: progress)),
                    ] else if (!game.isAnalysed)
                      Text(l10n.notAnalysed, style: faint),
                  ],
                ),
              ),
            ),
          ),
        ),
        MenuAnchor(
          menuChildren: [
            MenuItemButton(
              onPressed: onDelete,
              leadingIcon: const Icon(Icons.delete_outline),
              child: Text(l10n.deleteGame),
            ),
          ],
          builder: (context, menu, _) => IconButton(
            onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            tooltip: l10n.moreActions,
            icon: const Icon(Icons.more_vert),
          ),
        ),
        const SizedBox(width: 4),
      ],
    );
  }
}

/// A line with the name of a player, what they scored, and how well they played.
class _Player extends StatelessWidget {
  const _Player(this.game, this.side);

  final GameRow game;
  final Side side;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isWhite = side == Side.white;
    final name = (isWhite ? game.white : game.black) ?? (isWhite ? l10n.white : l10n.black);
    final accuracy = isWhite ? game.whiteAccuracy : game.blackAccuracy;
    final scores = game.result.split('-');
    final score = scores.length == 2 ? scores[isWhite ? 0 : 1].replaceAll('1/2', '½') : '';
    final style = theme.textTheme.titleMedium?.copyWith(
      fontWeight: score == '1' ? FontWeight.w700 : FontWeight.w400,
    );
    final percent = accuracy?.round().toString();
    return Row(
      children: [
        SizedBox(
          width: MediaQuery.textScalerOf(context).scale(20),
          child: Text(score, style: style),
        ),
        Expanded(
          child: Text(name, style: style, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        if (percent != null)
          Text(
            l10n.accuracyOf(percent),
            semanticsLabel: l10n.spokenAccuracy(percent),
            style: theme.textTheme.titleMedium?.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/games/add_player_dialog.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/import_dialog.dart';
import 'package:rooklab/features/games/player_icon.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/player_table.dart';

/// The players whose games the user looks at. Each leads to a page about them.
class GamesScreen extends ConsumerStatefulWidget {
  const GamesScreen({super.key, required this.boardMenu});

  /// Leads to the board. The games do not know the feature that has it.
  final Widget boardMenu;

  @override
  ConsumerState<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends ConsumerState<GamesScreen> {
  Future<void> _addPlayer() async {
    final player = await showAddPlayerDialog(context);
    if (player != null && mounted) context.go(groupLocation(player));
  }

  Future<void> _import() async {
    final games = await showImportDialog(context);
    if (games == null || !mounted) return;
    final library = ref.read(gameLibraryProvider.notifier);
    final added = library.add(games);
    if (added.any((it) => it.isNew)) ref.read(countProvider)(Event.sourceAdd(null));
    if (added case [(:final id, isNew: _)]) {
      // Whoever imports one game wants to know about that game.
      if (!library.row(id)!.isAnalysed) ref.read(gameAnalyserProvider.notifier).analyse([id]);
      context.go(ref.read(gameLocationProvider)(id));
      return;
    }
    final l10n = AppLocalizations.of(context);
    final newGames = added.where((it) => it.isNew).length;
    final others = added.length - newGames;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            [l10n.gamesImported(newGames), if (others > 0) l10n.alreadyThere(others)].join('. '),
          ),
        ),
      );
    // To where they are now. Most files are about one player.
    final group = ref.read(ownerProvider)(library.row(added.first.id)!);
    context.go(groupLocation(group));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final sites = GameSite.values.asNameMap();
    final players = [
      for (final row in ref.watch(playersProvider))
        if (sites[row.site] case final site?) (row: row, group: GamesOfPlayer(site, row.name)),
    ];
    final people = ref.watch(accountsOfPeopleProvider);
    final others = ref.watch(groupedGamesProvider(const OtherGames()));
    final isTemporary = ref.watch(isDatabaseTemporaryProvider);
    void openOthers() => context.go(groupLocation(const OtherGames()));

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.players),
        actions: [
          IconButton(
            onPressed: _import,
            tooltip: l10n.importGames,
            icon: const Icon(Icons.file_open_outlined),
          ),
          IconButton(
            onPressed: _addPlayer,
            tooltip: l10n.addPlayer,
            icon: const Icon(Icons.person_add_alt),
          ),
          IconButton(
            onPressed: openOthers,
            tooltip: l10n.otherGames,
            icon: const Icon(Icons.folder_outlined),
          ),
          widget.boardMenu,
          const SizedBox(width: 4),
        ],
      ),
      body: players.isEmpty
          ? _NoPlayers(
              isTemporary: isTemporary,
              others: others,
              onAdd: _addPlayer,
              onImport: _import,
              onOthers: openOthers,
            )
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
                  children: [
                    if (isTemporary)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Notice.error(l10n.gamesNotOpened),
                      ),
                    for (final (:row, :group) in players)
                      if (ref.watch(wholePersonProvider(group))
                          case final GamesOfPerson person) ...[
                        // With the first of their accounts.
                        if (people[person]!.first == group) _PersonRow(person, people[person]!),
                      ] else
                        _PlayerRow(row, group),
                    if (others.isNotEmpty)
                      _Entry(
                        leading: const AccentIcon(Icons.folder_outlined, accent: Accent.plum),
                        title: l10n.otherGames,
                        text: '${l10n.aboutOtherGames}\n${_countOf(l10n, others)}',
                        onTap: openOthers,
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}

String _countOf(AppLocalizations l10n, List<GroupedGame> games) => [
  l10n.gameCount(games.length),
  l10n.analysedCount(games.where((game) => game.row.isAnalysed).length),
].join(', ');

class _PlayerRow extends ConsumerWidget {
  const _PlayerRow(this.row, this.group);

  final PlayerRow row;
  final GamesOfPlayer group;

  void _remove(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(playersProvider.notifier).delete(row);
    final count = ref.read(countProvider);
    count(Event.itemRemove(Item.player));
    showWithUndo(
      context,
      l10n.playerRemoved(row.name),
      label: l10n.undo,
      onUndo: () {
        restore();
        count(Event.changeUndo(Item.player));
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final games = ref.watch(groupedGamesProvider(group));
    return _Entry(
      leading: PlayerIcon(site: group.site, name: group.name),
      title: row.name,
      text: [
        [group.site.title, if (row.isUser) l10n.you].join(' · '),
        if (games.isNotEmpty) _countOf(l10n, games),
      ].join('\n'),
      onTap: () => context.go(groupLocation(group)),
      trailing: IconButton(
        onPressed: () => _remove(context, ref),
        tooltip: l10n.forgetPlayer(row.name),
        icon: const Icon(Icons.close),
      ),
    );
  }
}

/// Somebody with several accounts.
class _PersonRow extends ConsumerWidget {
  const _PersonRow(this.person, this.accounts);

  final GamesOfPerson person;
  final List<GamesOfPlayer> accounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final games = ref.watch(groupedGamesProvider(person));
    final GamesOfPlayer(:site, :name) = accounts.first;
    return _Entry(
      leading: PlayerIcon(site: site, name: name),
      title: ref.watch(groupNameProvider(person)) ?? name,
      text: [
        {for (final account in accounts) account.site.title}.join(' · '),
        if (games.isNotEmpty) _countOf(l10n, games),
      ].join('\n'),
      onTap: () => context.go(groupLocation(person)),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.leading,
    required this.title,
    required this.text,
    required this.onTap,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String text;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: AsButton(
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                borderRadius: AppTheme.cardRadius,
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      leading,
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(title, style: theme.textTheme.titleMedium),
                            const SizedBox(height: 2),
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
            ),
          ),
        ),
        ?trailing,
      ],
    );
  }
}

class _NoPlayers extends StatelessWidget {
  const _NoPlayers({
    required this.isTemporary,
    required this.others,
    required this.onAdd,
    required this.onImport,
    required this.onOthers,
  });

  /// Whether there may be games that could not be opened.
  final bool isTemporary;

  /// The games that belong to no player. Without players they are all that there is.
  final List<GroupedGame> others;

  final VoidCallback onAdd;
  final VoidCallback onImport;
  final VoidCallback onOthers;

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
                  onPressed: onAdd,
                  icon: const Icon(Icons.person_add_alt),
                  label: Text(l10n.addPlayer),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: onImport,
                  icon: const Icon(Icons.file_open_outlined),
                  label: Text(l10n.importGames),
                ),
                if (others.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: onOthers,
                    icon: const Icon(Icons.folder_outlined),
                    label: Text(
                      '${l10n.otherGames}: ${_countOf(l10n, others)}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

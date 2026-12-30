import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/games/add_player_dialog.dart';
import 'package:rooklab/features/games/claim_player.dart';
import 'package:rooklab/features/games/group_location.dart';
import 'package:rooklab/features/games/import_dialog.dart';
import 'package:rooklab/features/games/player_icon.dart';
import 'package:rooklab/features/games/player_menu.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/game_library.dart';
import 'package:rooklab/online/players.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/player_table.dart';

/// The players whose games the user looks at. Each leads to a page about them, which is beside them if there is
/// enough room.
class GamesScreen extends ConsumerStatefulWidget {
  const GamesScreen({super.key, this.group, required this.pageOf, required this.boardMenu});

  /// Whose page is open. Null for only the players.
  final GameGroup? group;

  /// The page about a group, and whether the user has chosen it. Otherwise it is only there because there is room.
  final Widget Function(GameGroup group, {required bool hasBack, required bool isChosen}) pageOf;

  /// Leads to the board. The games do not know the feature that has it.
  final Widget boardMenu;

  @override
  ConsumerState<GamesScreen> createState() => _GamesScreenState();
}

class _GamesScreenState extends ConsumerState<GamesScreen> {
  Future<void> _addPlayer() async {
    // The first one is most often the user.
    final isUser = ref.read(playersProvider).every((it) => !it.isUser);
    final answer = await showAddPlayerDialog(context, isUser: isUser);
    if (answer == null || !mounted) return;
    ref.read(addPlayerProvider)(answer.player, isUser: answer.isUser);
    context.go(groupLocation(answer.player));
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

  /// How wide the list is beside a page.
  static const _listWidth = 340.0;

  /// How much a page and the list need at least, each.
  static const _minWidth = 500.0;

  @override
  Widget build(BuildContext context) {
    final players = ref.watch(knownPlayersProvider);
    final others = ref.watch(groupedGamesProvider(const OtherGames()));
    return LayoutBuilder(
      builder: (context, constraints) {
        final hasBoth =
            players.isNotEmpty &&
            columnsIn(context, constraints.maxWidth, minWidth: _minWidth) == 2;
        final group = widget.group ?? (hasBoth ? _first(players) : null);
        // The keys keep each of them as it is when the window gets another size.
        return Row(
          children: [
            if (hasBoth) ...[
              SizedBox(
                key: const ValueKey('players'),
                width: _listWidth,
                child: _list(players, others, selected: group),
              ),
              const VerticalDivider(width: 1),
            ],
            Expanded(
              key: const ValueKey('page'),
              child: group == null
                  ? _list(players, others)
                  : widget.pageOf(group, hasBack: !hasBoth, isChosen: widget.group != null),
            ),
          ],
        );
      },
    );
  }

  /// The user, or else whoever comes first.
  GameGroup _first(List<GamesOfPlayer> players) {
    final rows = ref.watch(playersProvider);
    final user = players.where((it) => rows.find(it.site, it.name)?.isUser ?? false).firstOrNull;
    return ref.watch(wholePersonProvider(user ?? players.first));
  }

  Widget _list(List<GamesOfPlayer> players, List<GroupedGame> others, {GameGroup? selected}) {
    final l10n = AppLocalizations.of(context);
    final people = ref.watch(accountsOfPeopleProvider);
    final rows = ref.watch(playersProvider);
    final isTemporary = ref.watch(isDatabaseTemporaryProvider);
    void openOthers() => context.go(groupLocation(const OtherGames()));

    return PageFrame(
      width: PageWidth.text,
      title: Text(l10n.destinationGames),
      actions: [widget.boardMenu],
      body: players.isEmpty
          ? _NoPlayers(
              isTemporary: isTemporary,
              others: others,
              onAdd: _addPlayer,
              onImport: _import,
              onOthers: openOthers,
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 24),
              children: [
                if (isTemporary)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Notice.error(l10n.gamesNotOpened),
                  ),
                for (final group in players)
                  if (ref.watch(wholePersonProvider(group)) case final GamesOfPerson person) ...[
                    // With the first of their accounts.
                    if (people[person]!.first == group)
                      _PersonRow(person, people[person]!, isSelected: person == selected),
                  ] else
                    _PlayerRow(
                      rows.find(group.site, group.name)!,
                      group,
                      isSelected: group == selected,
                    ),
                if (others.isNotEmpty)
                  _Entry(
                    leading: const AccentIcon(Icons.folder_outlined, accent: Accent.plum),
                    title: l10n.otherGames,
                    text: '${l10n.aboutOtherGames}\n${_countOf(l10n, others)}',
                    isSelected: selected is OtherGames,
                    onTap: openOthers,
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 0),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      FilledButton.tonalIcon(
                        onPressed: _addPlayer,
                        icon: const Icon(Icons.person_add_alt),
                        label: Text(l10n.addPlayer),
                      ),
                      OutlinedButton.icon(
                        onPressed: _import,
                        icon: const Icon(Icons.file_open_outlined),
                        label: Text(l10n.importGames),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}

String _countOf(AppLocalizations l10n, List<GroupedGame> games) => [
  l10n.gameCount(games.length),
  l10n.analysedCount(games.where((game) => game.row.isAnalysed).length),
].join(', ');

class _PlayerRow extends ConsumerWidget {
  const _PlayerRow(this.row, this.group, {required this.isSelected});

  final PlayerRow row;
  final GamesOfPlayer group;
  final bool isSelected;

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
      isSelected: isSelected,
      onTap: () => context.go(groupLocation(group)),
      trailing: PlayerMenu(row, group),
    );
  }
}

/// Somebody with several accounts.
class _PersonRow extends ConsumerWidget {
  const _PersonRow(this.person, this.accounts, {required this.isSelected});

  final GamesOfPerson person;
  final List<GamesOfPlayer> accounts;
  final bool isSelected;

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
      isSelected: isSelected,
      onTap: () => context.go(groupLocation(person)),
    );
  }
}

class _Entry extends StatelessWidget {
  const _Entry({
    required this.leading,
    required this.title,
    required this.text,
    this.isSelected = false,
    required this.onTap,
    this.trailing,
  });

  final Widget leading;
  final String title;
  final String text;

  /// Whether its page is beside the list.
  final bool isSelected;

  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: AsButton(
            isSelected: isSelected ? true : null,
            child: Material(
              color: isSelected ? theme.colorScheme.secondaryContainer : Colors.transparent,
              borderRadius: AppTheme.cardRadius,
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
                Icon(Icons.list_alt, size: 48, color: theme.colorScheme.primary),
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

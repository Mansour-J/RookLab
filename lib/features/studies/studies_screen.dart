import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chess/pgn_file.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/studies/folder_picker.dart';
import 'package:rooklab/features/studies/keep_dialog.dart';
import 'package:rooklab/features/studies/study_files.dart';
import 'package:rooklab/features/studies/study_tile.dart';
import 'package:rooklab/features/studies/study_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/choose_games.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/notation/load_dialog.dart';
import 'package:rooklab/pictures/scan_page.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/study_table.dart' show FolderRow;
import 'package:rooklab/studies/folders.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/studies/studies.dart';
import 'package:rooklab/training/study_training.dart';
import 'package:rooklab/training/training.dart';

/// In which order studies are shown.
enum StudyOrder { opened, newest, name }

/// What the user keeps in a [folder], or what is in none, with the folders there.
class StudiesScreen extends ConsumerStatefulWidget {
  const StudiesScreen({super.key, this.folder});

  final String? folder;

  @override
  ConsumerState<StudiesScreen> createState() => _StudiesScreenState();
}

class _StudiesScreenState extends ConsumerState<StudiesScreen> {
  final _search = TextEditingController();
  var _order = StudyOrder.opened;

  /// What the user has chosen, to do something with all of it. Null while they do not choose.
  Set<String>? _selected;

  /// No file of a book is as long as this. Somebody with more wants the list of games, and not studies.
  static const _mostFromFiles = 1000;

  static const _minTile = 380.0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// What is shown: everything that fits what the user has typed, or what is in this folder.
  List<Study> _shown(FolderTree tree) {
    final words = _search.text.toLowerCase().split(RegExp(r'\s+')).where((it) => it.isNotEmpty);
    final within = widget.folder == null ? null : tree.within(widget.folder!);
    final shown = [
      for (final study in ref.watch(studiesProvider))
        if (words.isEmpty
            ? placeOf(study, tree) == tree[widget.folder]?.id
            : (within == null || within.contains(study.folder)) && _fits(study, words, tree))
          study,
    ];
    int byTime(DateTime a, DateTime b) => b.compareTo(a);
    return shown..sort(
      (a, b) => switch (_order) {
        StudyOrder.opened => byTime(a.openedAt ?? a.addedAt, b.openedAt ?? b.addedAt),
        StudyOrder.newest => byTime(a.addedAt, b.addedAt),
        StudyOrder.name => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
      },
    );
  }

  static bool _fits(Study study, Iterable<String> words, FolderTree tree) {
    final text = [
      study.name,
      ...study.tags,
      for (final folder in tree.pathTo(study.folder)) folder.name,
    ].join(' ').toLowerCase();
    return words.every(text.contains);
  }

  Future<void> _addFromStart() => _keep([(name: '', game: Game(), side: Side.white)], opens: true);

  Future<void> _addFromText() async {
    final game = await showLoadDialog(context, chooseFiles: ref.read(chooseGameTextsProvider));
    if (game == null || !mounted) return;
    await _keep([
      (name: game.tags.players ?? '', game: game.toStart(), side: game.start.position.turn),
    ], opens: true);
  }

  Future<void> _addFromFiles() async {
    final l10n = AppLocalizations.of(context);
    final files = await ref.read(choosePgnFilesProvider)();
    if (files.isEmpty || !mounted) return;
    final games = [
      for (final file in files)
        for (final (:reading, problem: _) in readGames(
          decodePgn(file.bytes),
        ).take(_mostFromFiles + 1))
          ?reading?.game,
    ];
    if (games.isEmpty) return _say(l10n.studyNotRead);
    final ids = await _keep([
      for (final (index, game) in games.take(_mostFromFiles).indexed)
        (
          name: game.tags.players ?? '${files.first.name.split('.').first} ${index + 1}',
          game: game,
          side: game.start.position.turn,
        ),
    ]);
    if (ids.isEmpty || !mounted) return;
    _say(
      games.length > _mostFromFiles
          ? l10n.studyImportedFirst(_mostFromFiles)
          : l10n.studyImported(ids.length),
    );
  }

  Future<List<String>> _keep(
    List<({String name, Game game, Side side})> studies, {
    bool opens = false,
  }) async {
    final ids = await showKeepDialog(context, studies, folder: widget.folder);
    if (opens && ids.isNotEmpty && mounted) ref.read(openStudyProvider)(ids.single);
    return ids;
  }

  Future<void> _addFolder() async {
    final l10n = AppLocalizations.of(context);
    final name = await showNameDialog(
      context,
      title: l10n.studyNewFolder,
      label: l10n.studyFolderName,
    );
    if (name == null || !mounted) return;
    ref.read(foldersProvider.notifier).add(name, parent: widget.folder);
  }

  void _say(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  void _toggle(String id) => setState(() {
    final selected = {...?_selected};
    if (!selected.remove(id)) selected.add(id);
    _selected = selected;
  });

  List<Study> get _chosen => [
    for (final study in ref.read(studiesProvider))
      if (_selected?.contains(study.id) ?? false) study,
  ];

  Future<void> _moveChosen() async {
    final chosen = await showFolderPicker(context, current: widget.folder);
    if (chosen == null || !mounted) return;
    final controller = ref.read(studiesProvider.notifier);
    for (final study in _chosen) {
      controller.change(study.id, (study) => study.copyWith(folder: () => chosen.id));
    }
    setState(() => _selected = null);
  }

  bool get _canTrainChosen {
    final cards = ref.watch(studyCardsProvider);
    return _selected!.any((id) => cards.of(id).isNotEmpty);
  }

  /// Adds tags to those that they have already.
  Future<void> _tagChosen() async {
    final l10n = AppLocalizations.of(context);
    final text = await showNameDialog(context, title: l10n.studyAddTags, label: l10n.studyTags);
    if (text == null || !mounted) return;
    final controller = ref.read(studiesProvider.notifier);
    for (final study in _chosen) {
      controller.change(study.id, (it) => it.copyWith(tags: {...it.tags, ...readTags(text)}));
    }
    setState(() => _selected = null);
  }

  void _deleteChosen() {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(studiesProvider.notifier);
    final restores = [for (final study in _chosen) controller.delete(study.id)];
    setState(() => _selected = null);
    if (restores.isEmpty) return;
    showWithUndo(
      context,
      l10n.studiesDeleted(restores.length),
      label: l10n.undo,
      onUndo: () {
        for (final restore in restores.reversed) {
          restore();
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tree = ref.watch(foldersProvider);
    final folder = tree[widget.folder];
    final isSearching = _search.text.trim().isNotEmpty;
    final studies = _shown(tree);
    final folders = isSearching ? const <FolderRow>[] : tree.below(folder?.id);
    final isEmpty = ref.watch(studiesProvider).isEmpty && tree.all.isEmpty;
    final parent = tree[folder?.parent];
    final selected = _selected;

    return PageFrame(
      leading: IconButton(
        onPressed: () => selected != null
            ? setState(() => _selected = null)
            : context.go(folder == null ? '/training' : folderLocation(parent?.id)),
        tooltip: switch (null) {
          _ when selected != null => l10n.cancel,
          _ when folder == null => l10n.backToToday,
          _ when parent == null => l10n.studyBack,
          _ => l10n.studyBackToFolder(parent.name),
        },
        icon: Icon(selected == null ? Icons.arrow_back : Icons.close),
      ),
      title: Text(
        selected != null ? l10n.studySelected(selected.length) : folder?.name ?? l10n.studies,
      ),
      actions: selected != null
          ? const []
          : [
              if (studies.length > 1)
                _Menu(
                  icon: Icons.sort,
                  label: l10n.studySort,
                  items: [
                    for (final order in StudyOrder.values)
                      (
                        icon: order == _order ? Icons.check : null,
                        label: switch (order) {
                          StudyOrder.opened => l10n.studySortOpened,
                          StudyOrder.newest => l10n.studySortNewest,
                          StudyOrder.name => l10n.studySortName,
                        },
                        onPressed: () => setState(() => _order = order),
                      ),
                  ],
                ),
              if (studies.isNotEmpty)
                IconButton(
                  onPressed: () => setState(() => _selected = {}),
                  tooltip: l10n.studySelect,
                  icon: const Icon(Icons.checklist),
                ),
              _Menu(
                icon: Icons.add,
                label: l10n.studyNew,
                hasLabel: true,
                items: [
                  (
                    icon: Icons.grid_on_outlined,
                    label: l10n.studyFromStart,
                    onPressed: () => unawaited(_addFromStart()),
                  ),
                  (
                    icon: Icons.content_paste,
                    label: l10n.studyFromText,
                    onPressed: () => unawaited(_addFromText()),
                  ),
                  (
                    icon: Icons.file_open_outlined,
                    label: l10n.studyFromFile,
                    onPressed: () => unawaited(_addFromFiles()),
                  ),
                  (
                    icon: Icons.document_scanner_outlined,
                    label: l10n.studyFromPicture,
                    // The way back leads here again.
                    onPressed: () => unawaited(context.push(scanLocation)),
                  ),
                  (
                    icon: Icons.create_new_folder_outlined,
                    label: l10n.studyNewFolder,
                    onPressed: () => unawaited(_addFolder()),
                  ),
                ],
              ),
            ],
      bottom: selected == null || selected.isEmpty
          ? null
          : _ForChosen(
              onTrain: _canTrainChosen
                  ? () => context.go(trainLocation(studies: selected, folder: folder?.id))
                  : null,
              onMove: () => unawaited(_moveChosen()),
              onTag: () => unawaited(_tagChosen()),
              onSave: () => unawaited(saveStudies(context, ref, _chosen)),
              onPrint: () => printStudies(ref, _chosen, title: folder?.name),
              onDelete: _deleteChosen,
            ),
      body: isEmpty
          ? const _Empty()
          : LayoutBuilder(
              builder: (context, constraints) {
                final columns = columnsIn(context, constraints.maxWidth, minWidth: _minTile);
                final rows = (studies.length / columns).ceil();
                return CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: _Top(
                        folder: folder?.id,
                        search: _search,
                        onSearch: (_) => setState(() {}),
                      ),
                    ),
                    SliverList.list(
                      children: [
                        for (final folder in folders) _Folder(folder, isChoosing: selected != null),
                      ],
                    ),
                    if (studies.isEmpty && isSearching)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(l10n.studyNothingFound, textAlign: TextAlign.center),
                        ),
                      ),
                    if (studies.isNotEmpty && folder == null && folders.isNotEmpty)
                      SliverToBoxAdapter(child: _Heading(l10n.studyInbox)),
                    // There can be very many, and for the picture of each its moves have to be read.
                    SliverList.builder(
                      itemCount: rows,
                      itemBuilder: (_, row) => Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          for (var i = row * columns; i < (row + 1) * columns; i++)
                            Expanded(
                              child: i >= studies.length
                                  ? const SizedBox()
                                  : StudyTile(
                                      studies[i],
                                      key: ValueKey(studies[i].id),
                                      isSelected: selected?.contains(studies[i].id),
                                      onSelect: () => _toggle(studies[i].id),
                                    ),
                            ),
                        ],
                      ),
                    ),
                    const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
                  ],
                );
              },
            ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 20, 16, 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}

/// The training of all that is here, and the search.
class _Top extends ConsumerWidget {
  const _Top({required this.folder, required this.search, required this.onSearch});

  final String? folder;
  final TextEditingController search;
  final ValueChanged<String> onSearch;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final cards = cardsIn(ref.watch(studyCardsProvider), ref.watch(foldersProvider), folder);
    final status = statusOf(cards, today, l10n);
    final hasWork = cards.any((it) => it.isNew || it.isDueOn(today));
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          if (status != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
                child: Row(
                  children: [
                    Expanded(child: Text(status)),
                    const SizedBox(width: 12),
                    (hasWork ? FilledButton.new : OutlinedButton.new)(
                      onPressed: () => context.go(trainLocation(folder: folder)),
                      child: Text(l10n.studyTrain),
                    ),
                  ],
                ),
              ),
            ),
          TextField(
            controller: search,
            onChanged: onSearch,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: l10n.studySearch,
              isDense: true,
            ),
          ),
        ],
      ),
    );
  }
}

/// The cards of the studies in a [folder] and below it, or all of them.
List<StudyCard> cardsIn(StudyCards cards, FolderTree tree, String? folder) {
  if (folder == null) return cards.all;
  final within = tree.within(folder);
  return [
    for (final card in cards.all)
      if (within.contains(card.study.folder)) card,
  ];
}

class _Folder extends ConsumerWidget {
  const _Folder(this.folder, {required this.isChoosing});

  final FolderRow folder;

  /// Whether studies are being chosen. Folders are not among them.
  final bool isChoosing;

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final name = await showNameDialog(
      context,
      title: l10n.studyRenameFolder,
      label: l10n.studyFolderName,
      name: folder.name,
    );
    if (name != null && context.mounted) {
      ref.read(foldersProvider.notifier).rename(folder.id, name);
    }
  }

  Future<void> _move(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(foldersProvider.notifier);
    final chosen = await showFolderPicker(
      context,
      current: folder.parent,
      without: ref.read(foldersProvider).within(folder.id),
    );
    if (chosen != null) controller.move(folder.id, chosen.id);
  }

  void _delete(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final restore = ref.read(foldersProvider.notifier).delete(folder.id);
    showWithUndo(context, l10n.studyFolderDeleted, label: l10n.undo, onUndo: restore);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final tree = ref.watch(foldersProvider);
    final within = tree.within(folder.id);
    final count = ref.watch(studiesProvider).where((it) => within.contains(it.folder)).length;
    final today = ref.watch(trainingProvider.select((state) => state.today));
    final status = statusOf(cardsIn(ref.watch(studyCardsProvider), tree, folder.id), today, l10n);
    return ListTile(
      enabled: !isChoosing,
      leading: const Icon(Icons.folder_outlined),
      title: Text(folder.name),
      subtitle: Text([l10n.studyIn(count), ?status].join(' · ')),
      onTap: () => context.go(folderLocation(folder.id)),
      trailing: isChoosing
          ? null
          : _Menu(
              icon: Icons.more_vert,
              label: '${l10n.moreActions}: ${folder.name}',
              items: [
                (
                  icon: Icons.edit_outlined,
                  label: l10n.studyRenameFolder,
                  onPressed: () => unawaited(_rename(context, ref)),
                ),
                (
                  icon: Icons.drive_file_move_outline,
                  label: l10n.studyMove,
                  onPressed: () => unawaited(_move(context, ref)),
                ),
                if (count > 0)
                  (
                    icon: Icons.print_outlined,
                    label: l10n.sheetMake,
                    onPressed: () => printStudies(ref, [
                      for (final study in ref.read(studiesProvider))
                        if (within.contains(study.folder)) study,
                    ], title: folder.name),
                  ),
                (
                  icon: Icons.delete_outline,
                  label: l10n.studyDelete,
                  onPressed: () => _delete(context, ref),
                ),
              ],
            ),
    );
  }
}

/// What can be done with all that the user has chosen.
class _ForChosen extends StatelessWidget {
  const _ForChosen({
    required this.onTrain,
    required this.onMove,
    required this.onTag,
    required this.onSave,
    required this.onPrint,
    required this.onDelete,
  });

  /// Null if there is nothing to ask about them.
  final VoidCallback? onTrain;

  final VoidCallback onMove;
  final VoidCallback onTag;
  final VoidCallback onSave;
  final VoidCallback onPrint;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            for (final (icon, label, action) in [
              if (onTrain != null) (Icons.school_outlined, l10n.studyTrain, onTrain),
              (Icons.drive_file_move_outline, l10n.studyMove, onMove),
              (Icons.sell_outlined, l10n.studyAddTags, onTag),
              (Icons.save_alt, l10n.saveGame, onSave),
              (Icons.print_outlined, l10n.studyPrint, onPrint),
              (Icons.delete_outline, l10n.studyDelete, onDelete),
            ])
              TextButton.icon(onPressed: action, icon: Icon(icon), label: Text(label)),
          ],
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            children: [
              Icon(Icons.collections_bookmark, size: 48, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                l10n.studiesEmpty,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

typedef _MenuItem = ({IconData? icon, String label, VoidCallback onPressed});

class _Menu extends StatelessWidget {
  const _Menu({
    required this.icon,
    required this.label,
    this.hasLabel = false,
    required this.items,
  });

  final IconData icon;
  final String label;

  /// Whether the button says what it is for.
  final bool hasLabel;
  final List<_MenuItem> items;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: [
      for (final (:icon, :label, :onPressed) in items)
        AsButton(
          child: MenuItemButton(
            onPressed: onPressed,
            leadingIcon: Icon(icon),
            child: Padding(padding: const EdgeInsetsDirectional.only(end: 12), child: Text(label)),
          ),
        ),
    ],
    builder: (context, menu, _) {
      void toggle() => menu.isOpen ? menu.close() : menu.open();
      return hasLabel
          ? TextButton.icon(onPressed: toggle, icon: Icon(icon), label: Text(label))
          : IconButton(onPressed: toggle, tooltip: label, icon: Icon(icon));
    },
  );
}

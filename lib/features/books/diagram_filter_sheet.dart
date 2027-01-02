import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/documents/documents.dart';
import 'package:rooklab/features/books/diagram_filter.dart';
import 'package:rooklab/features/books/diagram_traits.dart';
import 'package:rooklab/features/books/pieces_dialog.dart';
import 'package:rooklab/l10n/app_localizations.dart';

extension DiagramPhaseWords on DiagramPhase {
  String label(AppLocalizations l10n) => switch (this) {
    DiagramPhase.opening => l10n.themeOpening,
    DiagramPhase.middlegame => l10n.themeMiddlegame,
    DiagramPhase.ending => l10n.themeEndgame,
  };
}

extension on PositionMatch {
  String label(AppLocalizations l10n) => switch (this) {
    PositionMatch.exact => l10n.documentMatchExact,
    PositionMatch.onSquares => l10n.documentMatchSquares,
    PositionMatch.anywhere => l10n.documentMatchAnywhere,
  };
}

/// Each thing that [filter] asks for, and the filter without it. The words in the search field are not among them.
List<({String label, DiagramFilter without})> chosenIn(
  DiagramFilter filter,
  AppLocalizations l10n, {
  required String? book,
}) => [
  if (filter.document != null) (label: book ?? '', without: filter.copyWith(document: () => null)),
  if (filter.pieces case (board: _, :final match)?)
    (label: match.label(l10n), without: filter.copyWith(pieces: () => null)),
  if (filter.opening case final opening?)
    (label: opening, without: filter.copyWith(opening: () => null)),
  if (filter.phase case final phase?)
    (label: phase.label(l10n), without: filter.copyWith(phase: () => null)),
  for (final theme in filter.themes)
    (
      label: l10n.documentTheme(theme.name),
      without: filter.copyWith(themes: {...filter.themes}..remove(theme)),
    ),
  if (filter.hasNote) (label: l10n.documentWithNote, without: filter.copyWith(hasNote: false)),
  if (filter.isUnsure) (label: l10n.documentUnsure, without: filter.copyWith(isUnsure: false)),
];

/// Lets the user say which diagrams they want to see. What is behind it follows at once.
///
/// From the bottom on phones held upright, where a thumb is, and otherwise in the middle.
Future<void> showDiagramFilter(BuildContext context, ValueNotifier<DiagramFilter> filter) {
  final l10n = AppLocalizations.of(context);
  if (WindowSize.of(context) != WindowSize.compact) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.filter),
        scrollable: true,
        content: SizedBox(width: 480, child: _Choices(filter)),
        actions: [_Clear(filter), _Show(filter)],
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    // In front of the main navigation, like every dialog.
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(l10n.filter, style: Theme.of(context).textTheme.titleLarge),
                  ),
                ),
                _Clear(filter),
              ],
            ),
            Flexible(child: SingleChildScrollView(child: _Choices(filter))),
            const SizedBox(height: 16),
            _Show(filter),
          ],
        ),
      ),
    ),
  );
}

class _Clear extends StatelessWidget {
  const _Clear(this.filter);

  final ValueNotifier<DiagramFilter> filter;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: () => filter.value = DiagramFilter(text: filter.value.text),
    child: Text(AppLocalizations.of(context).clearFilter),
  );
}

/// Says how many there are, before the user looks at them.
class _Show extends ConsumerWidget {
  const _Show(this.filter);

  final ValueNotifier<DiagramFilter> filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final diagrams = ref.watch(soughtDiagramsProvider);
    return ValueListenableBuilder(
      valueListenable: filter,
      builder: (context, filter, _) => FilledButton(
        onPressed: () => Navigator.pop(context),
        child: Text(
          AppLocalizations.of(context)
              .documentShowFound(diagrams.where((it) => it.matches(filter)).length),
        ),
      ),
    );
  }
}

class _Choices extends ConsumerWidget {
  const _Choices(this.filter);

  final ValueNotifier<DiagramFilter> filter;

  void _select(BuildContext context, DiagramFilter next) {
    filter.value = next;
    SelectionFeedback.give(context);
  }

  Future<void> _setUp(BuildContext context) async {
    final pieces = filter.value.pieces;
    final board = await showPiecesDialog(context, board: pieces?.board);
    if (board == null) return;
    filter.value = filter.value.copyWith(
      pieces: () => (board: board, match: pieces?.match ?? PositionMatch.onSquares),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final diagrams = ref.watch(soughtDiagramsProvider);
    final found = {for (final it in diagrams) it.book.id};
    final books = [
      for (final book in ref.watch(documentsProvider))
        if (found.contains(book.id)) book,
    ];
    final openings = {for (final it in diagrams) ?familyOf(it.opening)}.toList()..sort();
    return ValueListenableBuilder(
      valueListenable: filter,
      builder: (context, filter, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Heading(l10n.documentPosition),
          if (filter.pieces case (:final board, :final match)?)
            Row(
              spacing: 16,
              children: [
                MiniBoard(fen: '${board.fen} w - -', size: 112),
                Expanded(
                  child: RadioGroup<PositionMatch>(
                    groupValue: match,
                    onChanged: (match) => _select(
                      context,
                      filter.copyWith(pieces: () => (board: board, match: match ?? .exact)),
                    ),
                    child: Column(
                      children: [
                        for (final match in PositionMatch.values)
                          RadioListTile(
                            value: match,
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            title: Text(match.label(l10n)),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => unawaited(_setUp(context)),
              icon: const Icon(Icons.grid_on_outlined),
              label: Text(
                filter.pieces == null ? l10n.documentSetUpPieces : l10n.documentChangePieces,
              ),
            ),
          ),
          if (books.length > 1) ...[
            _Heading(l10n.documentBook),
            _Menu(
              all: l10n.documentAllBooks,
              values: {for (final book in books) book.id: book.title},
              selected: filter.document,
              onSelected: (id) => _select(context, filter.copyWith(document: () => id)),
            ),
          ],
          if (openings.isNotEmpty) ...[
            _Heading(l10n.documentOpening),
            _Menu(
              all: l10n.documentAnyOpening,
              values: {for (final opening in openings) opening: opening},
              selected: filter.opening,
              onSelected: (opening) => _select(context, filter.copyWith(opening: () => opening)),
            ),
          ],
          _Heading(l10n.documentPhase),
          Wrap(
            spacing: 8,
            children: [
              for (final phase in DiagramPhase.values)
                FilterChip(
                  label: Text(phase.label(l10n)),
                  selected: phase == filter.phase,
                  onSelected: (isSelected) =>
                      _select(context, filter.copyWith(phase: () => isSelected ? phase : null)),
                ),
            ],
          ),
          _Heading(l10n.documentThemes),
          Wrap(
            spacing: 8,
            children: [
              for (final theme in DiagramTheme.values)
                FilterChip(
                  label: Text(l10n.documentTheme(theme.name)),
                  selected: filter.themes.contains(theme),
                  onSelected: (isSelected) => _select(
                    context,
                    filter.copyWith(
                      themes: isSelected
                          ? {...filter.themes, theme}
                          : ({...filter.themes}..remove(theme)),
                    ),
                  ),
                ),
            ],
          ),
          _Heading(l10n.documentOfKind),
          Wrap(
            spacing: 8,
            children: [
              FilterChip(
                label: Text(l10n.documentWithNote),
                selected: filter.hasNote,
                onSelected: (isSelected) => _select(context, filter.copyWith(hasNote: isSelected)),
              ),
              FilterChip(
                label: Text(l10n.documentUnsure),
                selected: filter.isUnsure,
                onSelected: (isSelected) => _select(context, filter.copyWith(isUnsure: isSelected)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16, bottom: 4),
    child: Semantics(
      header: true,
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    ),
  );
}

/// A choice between many, or [all] of them.
class _Menu extends StatelessWidget {
  const _Menu({
    required this.all,
    required this.values,
    required this.selected,
    required this.onSelected,
  });

  final String all;
  final Map<String, String> values;
  final String? selected;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) => DropdownButton<String?>(
    isExpanded: true,
    value: selected,
    onChanged: onSelected,
    items: [
      DropdownMenuItem(child: Text(all)),
      for (final MapEntry(key: value, value: label) in values.entries)
        DropdownMenuItem(
          value: value,
          child: Text(label, overflow: TextOverflow.ellipsis),
        ),
    ],
  );
}

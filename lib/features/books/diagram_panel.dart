import 'dart:async';

import 'package:dartchess/dartchess.dart' show Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/chessboard/open_on_board.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/documents/diagram.dart';
import 'package:rooklab/documents/diagrams.dart';
import 'package:rooklab/documents/document.dart';
import 'package:rooklab/features/books/document_dialogs.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/storage/document_table.dart';

/// Puts the analysis board beside a page, with [top] above it. The books do not know the feature that has it.
typedef BoardBeside = Widget Function({required Widget top, required VoidCallback onClose});

/// What the user has played from the diagrams since the app was started, so that it is there again when they come back
/// to one.
final diagramGamesProvider = NotifierProvider<DiagramGames, Map<DiagramPlace, Game>>(
  DiagramGames.new,
);

class DiagramGames extends Notifier<Map<DiagramPlace, Game>> {
  @override
  Map<DiagramPlace, Game> build() => const {};

  void keep(DiagramPlace place, Game game) => state = {...state, place: game};

  void forget(DiagramPlace place) => state = {...state}..remove(place);
}

/// A diagram as a game without moves. Null if its position is not legal.
Game? gameOfDiagram(Diagram diagram, {required String title, required AppLocalizations l10n}) =>
    switch (diagram.position) {
      null => null,
      final position => Game.from(
        GameNode(position: position),
        tags: {'Event': l10n.documentDiagramPage(title, diagram.place.page)},
      ),
    };

/// A diagram on the board, and what can be done with it.
class DiagramPanel extends ConsumerStatefulWidget {
  const DiagramPanel(
    this.diagram, {
    super.key,
    required this.title,
    required this.document,
    required this.board,
    required this.onOpen,
    required this.onShowPage,
    required this.onClose,
  });

  final Diagram diagram;

  /// Of the book.
  final String title;
  final Document document;
  final BoardBeside board;

  final ValueChanged<Diagram> onOpen;
  final VoidCallback onShowPage;
  final VoidCallback onClose;

  @override
  ConsumerState<DiagramPanel> createState() => _DiagramPanelState();
}

class _DiagramPanelState extends ConsumerState<DiagramPanel> {
  bool _isCorrecting = false;

  Diagram get _diagram => widget.diagram;

  DiagramsOnPages get _diagrams =>
      ref.read(diagramsOnPagesProvider(_diagram.place.document).notifier);

  @override
  void initState() {
    super.initState();
    _putOnBoardSoon();
  }

  @override
  void didUpdateWidget(DiagramPanel old) {
    super.didUpdateWidget(old);
    final isSame = old.diagram.place == _diagram.place;
    if (isSame && old.diagram.fen == _diagram.fen && old.diagram.bottom == _diagram.bottom) return;
    _putOnBoardSoon();
  }

  /// Not while widgets are built, because others show the same board.
  void _putOnBoardSoon() => WidgetsBinding.instance
    ..addPostFrameCallback((_) {
      if (mounted) _putOnBoard(ref.read(diagramGamesProvider)[_diagram.place]);
    })
    ..ensureVisualUpdate();

  void _putOnBoard(Game? played) {
    final game = _isOfDiagram(played)
        ? played
        : gameOfDiagram(_diagram, title: widget.title, l10n: AppLocalizations.of(context));
    if (game != null) ref.read(putOnBoardProvider)(game, _diagram.bottom);
  }

  bool _isOfDiagram(Game? game) =>
      game != null && game.start.position.fen == _diagram.position?.fen;

  void _startAgain() {
    ref.read(diagramGamesProvider.notifier).forget(_diagram.place);
    _putOnBoard(null);
  }

  Future<void> _correct() async {
    if (_isCorrecting) return;
    setState(() => _isCorrecting = true);
    final diagram = _diagram;
    final diagrams = _diagrams;
    final correct = ref.read(correctBoardProvider);
    final find = ref.read(findBoardsProvider);
    try {
      final seen = await lookAgain(widget.document, diagram, find);
      if (!mounted) return;
      if (seen == null) {
        showMessage(context, AppLocalizations.of(context).documentNotDrawn);
        return;
      }
      final corrected = await correct(seen.picture, seen.found);
      if (corrected == null || !mounted) return;
      diagrams.correct(diagram, fen: corrected.position.fen, bottom: corrected.bottom);
    } finally {
      if (mounted) setState(() => _isCorrecting = false);
    }
  }

  void _setTurn(Side turn) {
    final fields = _diagram.fen.split(' ');
    fields[1] = turn == Side.white ? 'w' : 'b';
    // Nobody can have just moved a pawn two steps if it is the turn of its own side.
    if (fields.length > 3) fields[3] = '-';
    _diagrams.correct(_diagram, fen: fields.join(' '), bottom: _diagram.bottom);
  }

  void _remove() {
    final l10n = AppLocalizations.of(context);
    final restore = _diagrams.remove(_diagram);
    widget.onClose();
    showWithUndo(context, l10n.documentNoDiagramDone, label: l10n.undo, onUndo: restore);
  }

  void _writeNote() {
    final diagram = _diagram;
    final diagrams = _diagrams;
    final l10n = AppLocalizations.of(context);
    unawaited(
      writeNote(
        context,
        title: l10n.documentDiagramPlace(diagram.place.page, diagram.place.number),
        note: diagram.note ?? '',
        onChanged: (note) => diagrams.setNote(diagram, note),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(gameOnBoardProvider, (_, game) {
      if (_isOfDiagram(game)) ref.read(diagramGamesProvider.notifier).keep(_diagram.place, game);
    });
    final l10n = AppLocalizations.of(context);
    final position = _diagram.position;
    final pages = ref.watch(diagramsOnPagesProvider(_diagram.place.document));
    final all = [for (final page in pages.keys.toList()..sort()) ...pages[page]!];
    final index = all.indexWhere((it) => it.place == _diagram.place);
    final top = _Top(
      _diagram,
      onNote: _writeNote,
      onPrevious: index > 0 ? () => widget.onOpen(all[index - 1]) : null,
      onNext: index >= 0 && index < all.length - 1 ? () => widget.onOpen(all[index + 1]) : null,
      actions: [
        if (isPictured(widget.document, _diagram))
          (Icons.auto_fix_high, l10n.documentCorrect, _isCorrecting ? null : _correct),
        if (position != null) ...[
          if (position.turn == Side.white)
            (Icons.swap_horiz, l10n.documentBlackToMove, () => _setTurn(Side.black))
          else
            (Icons.swap_horiz, l10n.documentWhiteToMove, () => _setTurn(Side.white)),
          (Icons.restart_alt, l10n.documentStartAgain, _startAgain),
        ],
        (Icons.find_in_page_outlined, l10n.documentShowPage, widget.onShowPage),
        (Icons.layers_clear_outlined, l10n.documentNoDiagram, _remove),
      ],
    );
    if (position != null) return widget.board(top: top, onClose: widget.onClose);
    return _NotLegal(
      _diagram,
      top: top,
      onCorrect: _isCorrecting ? null : _correct,
      onClose: widget.onClose,
    );
  }
}

class _Top extends StatelessWidget {
  const _Top(
    this.diagram, {
    required this.onNote,
    required this.onPrevious,
    required this.onNext,
    required this.actions,
  });

  final Diagram diagram;
  final VoidCallback onNote;
  final VoidCallback? onPrevious;
  final VoidCallback? onNext;
  final List<(IconData, String, VoidCallback?)> actions;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final note = diagram.note;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          Expanded(
            child: AsButton(
              child: InkWell(
                onTap: onNote,
                borderRadius: const BorderRadius.all(Radius.circular(8)),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.documentDiagramPlace(diagram.place.page, diagram.place.number),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      Text(
                        note ?? l10n.documentAddNote,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: note == null
                              ? theme.colorScheme.primary
                              : theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          IconButton(
            onPressed: onPrevious,
            tooltip: l10n.documentPreviousDiagram,
            icon: const Icon(Icons.skip_previous),
          ),
          IconButton(
            onPressed: onNext,
            tooltip: l10n.documentNextDiagram,
            icon: const Icon(Icons.skip_next),
          ),
          MenuAnchor(
            menuChildren: [
              for (final (icon, label, action) in actions)
                AsButton(
                  child: MenuItemButton(
                    onPressed: action,
                    leadingIcon: Icon(icon),
                    child: Text(label),
                  ),
                ),
            ],
            builder: (context, menu, _) => IconButton(
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
              tooltip:
                  '${l10n.moreActions}: ${l10n.documentDiagramPlace(diagram.place.page, diagram.place.number)}',
              icon: const Icon(Icons.more_vert),
            ),
          ),
        ],
      ),
    );
  }
}

/// In place of the board, which only knows positions that are possible.
class _NotLegal extends StatelessWidget {
  const _NotLegal(
    this.diagram, {
    required this.top,
    required this.onCorrect,
    required this.onClose,
  });

  final Diagram diagram;
  final Widget top;
  final VoidCallback? onCorrect;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleChildScrollView(
      child: Column(
        children: [
          top,
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                MiniBoard(fen: diagram.fen, size: 240, orientation: diagram.bottom),
                const SizedBox(height: 16),
                Text(l10n.documentNotLegal, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: onCorrect,
                  icon: const Icon(Icons.auto_fix_high),
                  label: Text(l10n.documentCorrect),
                ),
                const SizedBox(height: 8),
                TextButton(onPressed: onClose, child: Text(l10n.documentCloseBoard)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

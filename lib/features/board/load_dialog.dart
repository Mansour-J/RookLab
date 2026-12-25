import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/features/board/game_status_text.dart';
import 'package:rooklab/features/board/game_title.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Asks for a game or a position as text. Returns null if there is none after all.
///
/// If [paste] is true, this starts with what is on the clipboard.
Future<Game?> showLoadDialog(BuildContext context, {bool paste = false}) => showDialog<Game>(
  context: context,
  builder: (context) => _LoadDialog(paste: paste),
);

class _LoadDialog extends StatefulWidget {
  const _LoadDialog({required this.paste});

  final bool paste;

  @override
  State<_LoadDialog> createState() => _LoadDialogState();
}

class _LoadDialogState extends State<_LoadDialog> {
  final _text = TextEditingController();

  /// What was made of the text, if anything.
  GameReading? _reading;

  /// Why nothing was made of it.
  String? _problem;

  @override
  void initState() {
    super.initState();
    if (widget.paste) _paste();
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on PlatformException {
      // On Windows, only one program at a time can use the clipboard.
    }
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      _show(problem: AppLocalizations.of(context).nothingToPaste);
    } else {
      _text.text = text;
      _read(text);
    }
  }

  void _read(String text) {
    if (text.trim().isEmpty) return _show();
    final l10n = AppLocalizations.of(context);
    try {
      final reading = readGame(text);
      if (reading.firstIllegalMove case final move? when reading.game.isAtEnd) {
        _show(problem: l10n.firstMoveIsIllegal(move));
      } else {
        _show(reading: reading);
      }
    } on GameTextException catch (exception) {
      _show(problem: exception.explain(l10n));
    }
  }

  void _show({GameReading? reading, String? problem}) => setState(() {
    _reading = reading;
    _problem = problem;
  });

  void _load() => Navigator.pop(context, _reading?.game);

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final canLoad = _reading != null;
    return CallbackShortcuts(
      // Enter alone starts a new line.
      bindings: {
        for (final isMac in [true, false])
          SingleActivator(LogicalKeyboardKey.enter, control: !isMac, meta: isMac): () {
            if (canLoad) _load();
          },
      },
      child: AlertDialog(
        title: Text(l10n.loadTitle),
        // With an open keyboard there is little room on a phone.
        scrollable: true,
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _text,
                onChanged: _read,
                // On a phone this would open a keyboard, and few people type a whole game there.
                autofocus: context.hasMouse,
                minLines: 5,
                maxLines: 8,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(hintText: l10n.loadHint),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _paste,
                icon: const Icon(Icons.content_paste),
                label: Text(l10n.paste),
              ),
              Semantics(
                container: true,
                liveRegion: true,
                child: AnimatedSize(
                  duration: Motion.of(context, Motion.quick),
                  alignment: Alignment.topLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_problem case final problem?) _Message.error(problem),
                      if (_reading case final reading?) ...[
                        _Summary(reading.game),
                        if (reading.gamesInText > 1)
                          _Message.warning(l10n.onlyFirstGame(reading.gamesInText)),
                        if (reading.firstIllegalMove case final move?)
                          _Message.warning(l10n.gameStopsBefore(move)),
                        if (reading.shortenedVariations case final count when count > 0)
                          _Message.warning(l10n.shortenedVariations(count)),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
          FilledButton(onPressed: canLoad ? _load : null, child: Text(l10n.loadGame)),
        ],
      ),
    );
  }
}

/// What is going to be loaded.
class _Summary extends StatelessWidget {
  const _Summary(this.game);

  final Game game;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final text = Theme.of(context).textTheme;
    final Game(:tags, :status) = game;
    final moves = game.toEnd().moves;
    // Counted the way players do: a move of each side is one.
    final number = moves.isEmpty ? 0 : moves.last.number - moves.first.number + 1;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tags.players ?? (moves.isEmpty ? l10n.position : l10n.game), style: text.titleSmall),
          Text(
            [
              ?tags.occasion,
              if (moves.isEmpty) status.headline(l10n) else l10n.numberOfMoves(number),
            ].join(', '),
            style: text.bodyMedium,
          ),
        ],
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message.error(this.text) : isError = true;
  const _Message.warning(this.text) : isError = false;

  final String text;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = isError ? theme.colorScheme.error : theme.colorScheme.tertiary;
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(isError ? Icons.error_outline : Icons.info_outline, size: 20, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.bodyMedium?.copyWith(color: isError ? color : null),
            ),
          ),
        ],
      ),
    );
  }
}

extension on GameTextException {
  String explain(AppLocalizations l10n) => switch (this) {
    NoGameInText() => l10n.noGameInText,
    UnsupportedVariant(:final name) => l10n.unsupportedVariant(name),
    UnknownNotation(:final word) => l10n.unknownNotation(word),
    InvalidPosition(:final problem) => switch (problem) {
      PositionProblem.format => l10n.invalidFenFormat,
      PositionProblem.board => l10n.invalidFenBoard,
      PositionProblem.sideToMove => l10n.invalidFenSideToMove,
      PositionProblem.castlingRights => l10n.invalidFenCastlingRights,
      PositionProblem.enPassantSquare => l10n.invalidFenEnPassantSquare,
      PositionProblem.moveCounters => l10n.invalidFenMoveCounters,
      PositionProblem.kings => l10n.invalidPositionKings,
      PositionProblem.oppositeCheck => l10n.invalidPositionOppositeCheck,
      PositionProblem.pawnsOnLastRank => l10n.invalidPositionPawns,
    },
  };
}

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/pointer.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/game_text_words.dart';
import 'package:rooklab/notation/game_title.dart';

/// Asks for a game or a position as text. Returns null if there is none after all.
///
/// If [paste] is true, this starts with what is on the clipboard. The [title], the [explanation] and the
/// [action] say what the game is for. If it is of no use for that, [problemIn] says why. [chooseFiles] lets the user
/// choose files and returns what is in them. With [pictures], a picture can take the place of a text, and then this
/// returns null too.
Future<Game?> showLoadDialog(
  BuildContext context, {
  bool paste = false,
  String? title,
  String? explanation,
  String? action,
  String? Function(Game game)? problemIn,
  Future<List<String>> Function()? chooseFiles,
  PictureWays? pictures,
}) => showDialog<Game>(
  context: context,
  builder: (context) => _LoadDialog(
    paste: paste,
    title: title,
    explanation: explanation,
    action: action,
    problemIn: problemIn,
    chooseFiles: chooseFiles,
    pictures: pictures,
  ),
);

/// Leads to the page for pictures, or opens the one on the clipboard and returns whether there is one.
typedef PictureWays = ({VoidCallback scan, Future<bool> Function() paste});

class _LoadDialog extends StatefulWidget {
  const _LoadDialog({
    required this.paste,
    required this.title,
    required this.explanation,
    required this.action,
    required this.problemIn,
    required this.chooseFiles,
    required this.pictures,
  });

  final bool paste;
  final String? title;
  final String? explanation;
  final String? action;
  final String? Function(Game game)? problemIn;
  final Future<List<String>> Function()? chooseFiles;
  final PictureWays? pictures;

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
      if (await widget.pictures?.paste() ?? false) {
        if (mounted) Navigator.pop(context);
        return;
      }
      if (!mounted) return;
      _show(problem: AppLocalizations.of(context).nothingToPaste);
    } else {
      _text.text = text;
      _read(text);
    }
  }

  Future<void> _chooseFiles() async {
    final List<String> texts;
    try {
      texts = await widget.chooseFiles!();
    } on Exception catch (error) {
      if (mounted) _show(problem: '$error');
      return;
    }
    if (texts.isEmpty || !mounted) return;
    // A blank line between them, as between two games in one file.
    final text = texts.join('\n\n');
    _text.text = text;
    _read(text);
  }

  void _read(String text) {
    if (text.trim().isEmpty) return _show();
    final l10n = AppLocalizations.of(context);
    try {
      final reading = readGame(text);
      if (reading.firstIllegalMove case final move? when reading.game.isAtEnd) {
        _show(problem: l10n.firstMoveIsIllegal(move));
      } else if (widget.problemIn?.call(reading.game) case final problem?) {
        _show(problem: problem);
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
        title: Text(widget.title ?? l10n.loadTitle),
        // With an open keyboard there is little room on a phone.
        scrollable: true,
        content: SizedBox(
          width: 480,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (widget.explanation case final explanation?) ...[
                Text(explanation),
                const SizedBox(height: 12),
              ],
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
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: _paste,
                    icon: const Icon(Icons.content_paste),
                    label: Text(l10n.paste),
                  ),
                  if (widget.chooseFiles != null)
                    OutlinedButton.icon(
                      onPressed: _chooseFiles,
                      icon: const Icon(Icons.file_open_outlined),
                      label: Text(l10n.chooseFiles),
                    ),
                  if (widget.pictures case (:final scan, paste: _))
                    OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        scan();
                      },
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: Text(l10n.scanTitle),
                    ),
                ],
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
                      if (_problem case final problem?) Notice.error(problem),
                      if (_reading case final reading?) ...[
                        _Summary(reading.game),
                        if (reading.gamesInText > 1)
                          Notice.warning(l10n.onlyFirstGame(reading.gamesInText)),
                        if (reading.firstIllegalMove case final move?)
                          Notice.warning(l10n.gameStopsBefore(move)),
                        if (reading.shortenedVariations case final count when count > 0)
                          Notice.warning(l10n.shortenedVariations(count)),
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
          FilledButton(
            onPressed: canLoad ? _load : null,
            child: Text(widget.action ?? l10n.loadGame),
          ),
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
              ?tags.occasion(l10n),
              if (moves.isEmpty) status.headline(l10n) else l10n.numberOfMoves(number),
            ].join(', '),
            style: text.bodyMedium,
          ),
        ],
      ),
    );
  }
}

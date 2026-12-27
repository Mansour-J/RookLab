import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chess/pgn_file.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_text_words.dart';
import 'package:rooklab/storage/files.dart';

/// Asks for files or text with games. Returns null if there is nothing to import after all.
Future<List<Game>?> showImportDialog(BuildContext context) =>
    showDialog<List<Game>>(context: context, builder: (context) => const _ImportDialog());

/// What was found in the texts.
class _Findings {
  final games = <Game>[];
  int withoutMoves = 0;
  int cutShort = 0;
  int unreadable = 0;
  GameTextException? firstProblem;

  void add(({GameReading? reading, GameTextException? problem}) result) {
    if (result.problem case final problem?) {
      unreadable++;
      firstProblem ??= problem;
      return;
    }
    final GameReading(:game, :firstIllegalMove) = result.reading!;
    if (firstIllegalMove != null && !game.isAtEnd) cutShort++;
    if (game.isAtEnd) {
      withoutMoves++;
    } else {
      games.add(game);
    }
  }
}

class _ImportDialog extends ConsumerStatefulWidget {
  const _ImportDialog();

  @override
  ConsumerState<_ImportDialog> createState() => _ImportDialogState();
}

class _ImportDialogState extends ConsumerState<_ImportDialog> {
  _Findings? _findings;
  String? _problem;
  bool _isReading = false;

  Future<void> _paste() async {
    String? text;
    try {
      text = (await Clipboard.getData(Clipboard.kTextPlain))?.text;
    } on PlatformException {
      // On Windows, only one program at a time can use the clipboard.
    }
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      setState(() {
        _findings = null;
        _problem = AppLocalizations.of(context).nothingToPaste;
      });
    } else {
      await _read([text]);
    }
  }

  Future<void> _chooseFiles() async {
    final List<ChosenFile> files;
    try {
      files = await ref.read(choosePgnFilesProvider)();
    } on Exception catch (error) {
      if (mounted) setState(() => _problem = '$error');
      return;
    }
    if (files.isNotEmpty && mounted) await _read(files.map((file) => decodePgn(file.bytes)));
  }

  /// A file can have thousands of games, so this lets the app draw a frame now and then.
  Future<void> _read(Iterable<String> texts) async {
    setState(() {
      _isReading = true;
      _findings = _problem = null;
    });
    final findings = _Findings();
    final watch = Stopwatch()..start();
    for (final text in texts) {
      for (final result in readGames(text)) {
        findings.add(result);
        if (watch.elapsedMilliseconds < 12) continue;
        await Future<void>.delayed(Duration.zero);
        if (!mounted) return;
        watch.reset();
      }
    }
    setState(() {
      _isReading = false;
      _findings = findings;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final findings = _findings;
    final games = findings?.games ?? const [];
    return AlertDialog(
      title: Text(l10n.importGames),
      scrollable: true,
      content: SizedBox(
        width: 440,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.explainImport),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _isReading ? null : _chooseFiles,
                  icon: const Icon(Icons.folder_open),
                  label: Text(l10n.chooseFiles),
                ),
                OutlinedButton.icon(
                  onPressed: _isReading ? null : _paste,
                  icon: const Icon(Icons.content_paste),
                  label: Text(l10n.paste),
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
                    if (_isReading)
                      Padding(
                        padding: const EdgeInsets.only(top: 16),
                        child: Text(l10n.readingGames),
                      ),
                    if (_problem case final problem?) Notice.error(problem),
                    if (findings != null) ...[
                      if (games.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 16),
                          child: Text(
                            l10n.gamesFound(games.length),
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                        ),
                      if (findings.firstProblem case final problem?)
                        Notice.error(l10n.gamesNotRead(findings.unreadable, problem.explain(l10n))),
                      if (findings.cutShort > 0)
                        Notice.warning(l10n.gamesCutShort(findings.cutShort)),
                      if (findings.withoutMoves > 0)
                        Notice.warning(l10n.gamesWithoutMoves(findings.withoutMoves)),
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
          onPressed: games.isEmpty ? null : () => Navigator.pop(context, games),
          child: Text(l10n.importCount(games.length)),
        ),
      ],
    );
  }
}

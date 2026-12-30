import 'dart:async';
import 'dart:convert';

import 'package:dartchess/dartchess.dart' show Chess, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/storage/training_table.dart';
import 'package:rooklab/training/openings.dart';
import 'package:rooklab/training/repertoire.dart';
import 'package:rooklab/training/saved_repertoires.dart';
import 'package:rooklab/training/training.dart';

/// The repertoires of the user.
class RepertoiresScreen extends ConsumerWidget {
  const RepertoiresScreen({super.key});

  Future<void> _create(BuildContext context, WidgetRef ref) async {
    final chosen = await showDialog<NameAndSide>(
      context: context,
      builder: (_) => const RepertoireDialog(),
    );
    if (chosen == null || !context.mounted) return;
    final id = ref
        .read(savedRepertoiresProvider.notifier)
        .add(chosen.name, Repertoire(chosen.side, Game()));
    context.go('/training/repertoire/$id');
  }

  /// All games of the files together become one repertoire, as other programs save one line as one game.
  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messages = ScaffoldMessenger.of(context);
    final files = await ref.read(choosePgnFilesProvider)();
    if (files.isEmpty) return;
    var all = Repertoire(Side.white, Game());
    var read = 0;
    var leftOut = 0;
    for (final file in files) {
      for (final (:reading, problem: _) in readGames(
        utf8.decode(file.bytes, allowMalformed: true),
      )) {
        final game = reading?.game;
        if (game == null || game.start.position != Chess.initial || game.start.children.isEmpty) {
          leftOut++;
          continue;
        }
        read++;
        all = all.withGame(game);
      }
    }
    if (read == 0) {
      messages
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(l10n.repertoireNotRead)));
      return;
    }
    if (!context.mounted) return;
    final name = files.first.name.replaceFirst(RegExp(r'\.\w+$'), '');
    final chosen = await showDialog<NameAndSide>(
      context: context,
      builder: (_) => RepertoireDialog(name: name),
    );
    if (chosen == null || !context.mounted) return;
    final id = ref
        .read(savedRepertoiresProvider.notifier)
        .add(chosen.name, Repertoire(chosen.side, all.game));
    messages
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            [
              l10n.repertoireImported(read),
              if (leftOut > 0) l10n.repertoireLeftOut(leftOut),
            ].join('. '),
          ),
        ),
      );
    context.go('/training/repertoire/$id');
  }

  /// One for each side. The lines stay among those that the user is learning.
  void _takeLines(BuildContext context, WidgetRef ref, List<OpeningLine> lines) {
    final l10n = AppLocalizations.of(context);
    final names = {Side.white: l10n.whiteRepertoire, Side.black: l10n.blackRepertoire};
    for (final MapEntry(key: side, value: name) in names.entries) {
      var repertoire = Repertoire(side, Game());
      for (final line in lines) {
        if (line.side == side) repertoire = repertoire.withMoves(Opening.gameOf(line.moves).moves);
      }
      if (repertoire.positions.isNotEmpty) {
        ref.read(savedRepertoiresProvider.notifier).add(name, repertoire);
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final lines = [
      for (final review in ref.watch(trainingProvider).reviews(TrainingKind.opening))
        OpeningLine.parse(review.item),
    ];
    final all = ref.watch(savedRepertoiresProvider);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go('/training'),
          tooltip: l10n.backToTraining,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(l10n.repertoires),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              if (all.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(l10n.noRepertoiresYet, style: Theme.of(context).textTheme.bodyLarge),
                ),
              for (final saved in all) _Entry(saved),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.icon(
                      onPressed: () => unawaited(_create(context, ref)),
                      icon: const Icon(Icons.add),
                      label: Text(l10n.newRepertoire),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => unawaited(_import(context, ref)),
                      icon: const Icon(Icons.file_open_outlined),
                      label: Text(l10n.repertoireFromFile),
                    ),
                    // Offered to begin with. Later it would only make the same ones again.
                    if (all.isEmpty && lines.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => _takeLines(context, ref, lines),
                        icon: const Icon(Icons.account_tree_outlined),
                        label: Text(l10n.repertoireFromLines),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Entry extends ConsumerWidget {
  const _Entry(this.saved);

  final SavedRepertoire saved;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final (:id, :name, :repertoire) = saved;
    final coverage = ref.watch(coverageProvider(id));
    final due = ref.watch(trainingProvider).positionsIn(repertoire).due.length;
    return ListTile(
      leading: Icon(repertoire.side == Side.white ? Icons.circle_outlined : Icons.circle),
      title: Text(name),
      subtitle: Text(
        [
          repertoire.side == Side.white ? l10n.whiteRepertoire : l10n.blackRepertoire,
          if (repertoire.positions.isEmpty)
            l10n.notCoveredYet
          else if (coverage != null)
            l10n.covered(coverage.percent),
          if (due > 0) l10n.dueCount(due),
        ].join(' · '),
      ),
      onTap: () => context.go('/training/repertoire/$id'),
    );
  }
}

typedef NameAndSide = ({String name, Side side});

/// Asks what a repertoire is called, and for which side it is. That cannot change later, because the moves
/// would make no sense for the other.
class RepertoireDialog extends StatefulWidget {
  const RepertoireDialog({super.key, this.name = '', this.side});

  final String name;

  /// Given if only the name is to be changed.
  final Side? side;

  @override
  State<RepertoireDialog> createState() => _RepertoireDialogState();
}

class _RepertoireDialogState extends State<RepertoireDialog> {
  late final _name = TextEditingController(text: widget.name);
  late Side _side = widget.side ?? Side.white;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _finish() {
    final l10n = AppLocalizations.of(context);
    final name = _name.text.trim();
    Navigator.pop(context, (
      name: name.isNotEmpty
          ? name
          : _side == Side.white
          ? l10n.whiteRepertoire
          : l10n.blackRepertoire,
      side: _side,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isNew = widget.side == null;
    return AlertDialog(
      title: Text(isNew ? l10n.newRepertoire : l10n.renameRepertoire),
      scrollable: true,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          if (isNew)
            SegmentedButton<Side>(
              segments: [
                ButtonSegment(value: Side.white, label: Text(l10n.asWhite)),
                ButtonSegment(value: Side.black, label: Text(l10n.asBlack)),
              ],
              selected: {_side},
              onSelectionChanged: (choice) => setState(() => _side = choice.single),
            ),
          TextField(
            controller: _name,
            decoration: InputDecoration(labelText: l10n.repertoireName),
            onSubmitted: (_) => _finish(),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.cancel)),
        FilledButton(onPressed: _finish, child: Text(isNew ? l10n.create : l10n.save)),
      ],
    );
  }
}

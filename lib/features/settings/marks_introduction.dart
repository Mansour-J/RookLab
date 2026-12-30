import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/settings/mark_examples.dart';
import 'package:rooklab/features/settings/mark_switch.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_finder.dart';
import 'package:rooklab/marks/mark_look.dart';
import 'package:rooklab/marks/marks_on_board.dart';
import 'package:rooklab/notation/game_status_text.dart';
import 'package:rooklab/notation/position_words.dart';

/// Shows what kinds of marks mean, one after the other, for people who do not know the words yet.
class MarksIntroduction extends StatefulWidget {
  const MarksIntroduction.threats({super.key}) : kinds = MarkKind.threats;

  const MarksIntroduction.keyElements({super.key}) : kinds = MarkKind.keyElements;

  final List<MarkKind> kinds;

  @override
  State<MarksIntroduction> createState() => _MarksIntroductionState();
}

class _MarksIntroductionState extends State<MarksIntroduction> {
  static const _maxBoard = 400.0;

  /// On a low screen the board is smaller than it could be, so that what is said about it can be seen too.
  static const _minBoard = 240.0;

  static const _maxText = 520.0;

  int _index = 0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final kinds = widget.kinds;
    final kind = kinds[_index];
    final isLast = _index == kinds.length - 1;
    final isAboutThreats = kinds == MarkKind.threats;

    final theme = Theme.of(context);
    final heading = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      child: Row(
        children: [
          MarkSign(kind),
          const SizedBox(width: 12),
          Expanded(
            // Read out when another one is there, because the button that leads to it stays the same.
            child: Semantics(
              container: true,
              header: true,
              liveRegion: true,
              child: Text(kind.title(l10n), style: theme.textTheme.titleLarge),
            ),
          ),
        ],
      ),
    );
    final text = [
      for (final (index, text) in [
        '${kind.meaning(l10n)}.',
        kind.example(l10n),
        if (_index == 0) isAboutThreats ? l10n.aboutThreats : l10n.aboutKeyElements,
      ].indexed)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Text(
            text,
            style: index == 0
                ? theme.textTheme.titleMedium
                : theme.textTheme.bodyLarge?.copyWith(
                    color: index == 1 ? null : theme.colorScheme.onSurfaceVariant,
                  ),
          ),
        ),
      const SizedBox(height: 8),
      MarkSwitch.explained(kind),
      const SizedBox(height: 8),
    ];

    return PageFrame(
      leading: const BackButton(),
      title: Text(isAboutThreats ? l10n.threats : l10n.keyElements),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                // Another one starts at the top again.
                key: ValueKey(kind),
                builder: (context, constraints) {
                  final Size(:width, :height) = constraints.biggest;
                  final isWide = width > height && width >= 560;
                  final board = _Example(
                    kind,
                    size: isWide
                        ? [_maxBoard, height - 32, width / 2 - 16].reduce(math.min)
                        : [
                            _maxBoard,
                            width - 32,
                            math.max(_minBoard, height - 190),
                          ].reduce(math.min),
                  );
                  if (!isWide) {
                    return SingleChildScrollView(
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: _maxText),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              heading,
                              Center(child: board),
                              ...text,
                            ],
                          ),
                        ),
                      ),
                    );
                  }
                  return Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Padding(padding: const EdgeInsets.all(16), child: board),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: _maxText),
                          child: SingleChildScrollView(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [heading, ...text],
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: _maxBoard + _maxText),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    TextButton(
                      onPressed: _index == 0 ? null : () => setState(() => _index--),
                      child: Text(l10n.back),
                    ),
                    Flexible(child: Text(l10n.exerciseNumber(_index + 1, kinds.length))),
                    FilledButton(
                      onPressed: isLast ? () => context.pop() : () => setState(() => _index++),
                      child: Text(isLast ? l10n.finish : l10n.nextOne),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A position with what the app marks there.
class _Example extends StatelessWidget {
  const _Example(this.kind, {required this.size});

  final MarkKind kind;
  final double size;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final game = Game(Chess.fromSetup(Setup.parseFen(kind.exampleFen)));
    final position = game.position;
    final marks = boardMarksOf(
      position,
      marksIn(position, {kind}),
      l10n,
      threat: kind == MarkKind.bestMove
          ? Game(position.withOtherTurn!).play(exampleBestMove).moves.single
          : null,
    );
    return Semantics(
      container: true,
      image: true,
      label: [
        l10n.boardDescription(game.status.headline(l10n), position.board.inWords(l10n)),
        marks.inWords,
      ].join('. '),
      child: MiniBoard(fen: kind.exampleFen, size: size, marks: marks, hasCoordinates: true),
    );
  }
}

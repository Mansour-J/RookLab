import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/scan/picture_view.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/guess_setup.dart';
import 'package:rooklab/setup/check_draft.dart';
import 'package:rooklab/setup/position_draft.dart';
import 'package:rooklab/setup/setup_board.dart';
import 'package:rooklab/setup/setup_options.dart';
import 'package:rooklab/setup/setup_tool.dart';

/// The board that was [found], beside its place in the picture, so that the user can correct it.
class CheckBoard extends StatefulWidget {
  const CheckBoard({
    super.key,
    required this.image,
    required this.found,
    required this.actions,
    this.others = const [],
  });

  final ui.Image image;
  final FoundBoard found;

  /// What can be done with the position. Gets null while it is not possible in chess.
  final Widget Function(CorrectedBoard? board) actions;

  /// What else there is to do, at the end.
  final List<Widget> others;

  /// What is less certain than this should be looked at.
  static const _certain = 0.9;

  @override
  State<CheckBoard> createState() => _CheckBoardState();
}

class _CheckBoardState extends State<CheckBoard> {
  late var _draft = PositionDraft.from(guessSetup(widget.found));
  late Side _bottom = widget.found.bottom;
  SetupTool _tool = const HandTool();

  /// The squares to look at, until the user changes them.
  late var _unsure = SquareSet.fromSquares([
    for (final (index, square) in widget.found.squares.indexed)
      if (square.certainty < CheckBoard._certain) Square(index),
  ]);

  void _change(PositionDraft draft) => setState(() {
    _unsure = SquareSet.fromSquares(
      _unsure.squares.where((it) => draft.board.pieceAt(it) == _draft.board.pieceAt(it)),
    );
    _draft = draft;
  });

  /// The picture stays as it is, so what was on a1 is on h8.
  void _turn(Side bottom) {
    if (bottom == _bottom) return;
    setState(() {
      _bottom = bottom;
      _draft = _draft.turned();
      _unsure = SquareSet.fromSquares(_unsure.squares.map((it) => Square(Square.h8 - it)));
    });
  }

  void _choose(SetupTool tool) {
    setState(() => _tool = tool);
    SelectionFeedback.give(context);
  }

  static const _gap = 16.0;
  static const _panelWidth = 340.0;

  /// What a board needs to be comfortable beside the picture.
  static const _comfortable = 380.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final (:position, :problem) = _draft.check(l10n);
    final picture = FlatBoard(
      image: widget.image,
      corners: widget.found.corners,
      ringed: _unsure,
      bottom: _bottom,
    );
    final board = SetupBoard(
      draft: _draft,
      orientation: _bottom,
      tool: _tool,
      onChanged: _change,
      ringed: _unsure,
    );
    final hint = Text(switch (_unsure.squares.map((it) => it.name).toList()..sort()) {
      _ when _draft.board.occupied.isEmpty => l10n.scanNothingInBox,
      [] => l10n.scanCompare,
      final unsure => l10n.scanUnsure(unsure.length, unsure.join(', ')),
    });
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (problem case final problem? when _draft.board.occupied.isNotEmpty)
          Semantics(container: true, liveRegion: true, child: Notice.warning(problem)),
        widget.actions(position == null ? null : (position: position, bottom: _bottom)),
      ],
    );
    final tools = [
      SetupTools(selected: _tool, onSelected: _choose),
      SetupOptions(draft: _draft, onChanged: _change),
      ChoiceBar<Side>(
        choices: [
          (value: Side.white, label: l10n.scanWhiteAtBottom, icon: null),
          (value: Side.black, label: l10n.scanBlackAtBottom, icon: null),
        ],
        selected: _bottom,
        onSelected: _turn,
      ),
    ];
    Widget scroll(List<Widget> children, {EdgeInsets padding = EdgeInsets.zero}) =>
        SingleChildScrollView(
          padding: padding,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: children,
          ),
        );

    return LayoutBuilder(
      builder: (context, constraints) {
        final Size(:width, :height) = constraints.biggest;
        final inner = height - _gap;
        if (width > height && width >= 600) {
          // Two boards and the panel, if the boards are still large enough then.
          final both = (width - _panelWidth - 4 * _gap) / 2;
          final isWide = math.min(both, inner) >= _comfortable;
          return Padding(
            padding: const EdgeInsets.fromLTRB(_gap, 0, _gap, _gap),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              spacing: _gap,
              children: [
                if (isWide) SizedBox.square(dimension: math.min(both, inner), child: picture),
                SizedBox.square(
                  dimension: isWide
                      ? math.min(both, inner)
                      : math.min(inner, width - _panelWidth - 3 * _gap),
                  child: board,
                ),
                SizedBox(
                  width: _panelWidth,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      if (!isWide)
                        SizedBox(
                          height: math.min(_panelWidth, inner * 0.42),
                          child: _Beside(picture: picture, hint: hint),
                        ),
                      Expanded(
                        child: scroll([
                          if (isWide) ...[hint, ...tools, actions] else ...[actions, ...tools],
                          ...widget.others,
                        ]),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          );
        }

        // The picture and the board stay in sight while the rest scrolls. What can be done comes first there: most
        // boards need no correction.
        final rest = inner - 110;
        final besideHint = math.min(math.max(96, rest * 0.33), width * 0.6).toDouble();
        final side = math.max(160, math.min(width, rest - besideHint)).toDouble();
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: SizedBox(
                height: besideHint,
                child: _Beside(picture: picture, hint: hint),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox.square(dimension: side, child: board),
            Expanded(
              // What the tools paint on would otherwise not end where this does.
              child: Material(
                type: MaterialType.transparency,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: scroll(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), [
                      actions,
                      ...tools,
                      ...widget.others,
                    ]),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The picture of a board, and words beside it. Large text scrolls.
class _Beside extends StatelessWidget {
  const _Beside({required this.picture, required this.hint});

  final Widget picture;
  final Widget hint;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 12,
    children: [
      AspectRatio(aspectRatio: 1, child: picture),
      Expanded(child: SingleChildScrollView(child: hint)),
    ],
  );
}

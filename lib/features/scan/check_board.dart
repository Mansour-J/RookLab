import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Side;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/scan/picture_view.dart';
import 'package:rooklab/features/scan/scanned_board.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/setup/position_draft.dart';
import 'package:rooklab/setup/setup_board.dart';
import 'package:rooklab/setup/setup_options.dart';
import 'package:rooklab/setup/setup_tool.dart';

/// A board beside its place in the picture, so that the user can correct the [draft] of it.
class CheckBoard extends StatefulWidget {
  const CheckBoard({
    super.key,
    required this.image,
    required this.corners,
    required this.draft,
    required this.onChanged,
    required this.actions,
    this.others = const [],
  });

  final ui.Image image;

  /// Of the board in the picture.
  final List<Offset> corners;

  final BoardDraft draft;
  final ValueChanged<BoardDraft> onChanged;

  /// What can be done with the position. Gets null while it is not possible in chess.
  final Widget Function(CorrectedBoard? board) actions;

  /// What else there is to do, at the end.
  final List<Widget> others;

  @override
  State<CheckBoard> createState() => _CheckBoardState();
}

class _CheckBoardState extends State<CheckBoard> {
  SetupTool _tool = const HandTool();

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
    final BoardDraft(:pieces, :bottom, :unsure, :isEmpty) = widget.draft;
    final (board: corrected, :problem) = widget.draft.check(l10n);
    void change(PositionDraft pieces) => widget.onChanged(widget.draft.withPieces(pieces));
    final picture = FlatBoard(
      image: widget.image,
      corners: widget.corners,
      ringed: unsure,
      bottom: bottom,
    );
    final board = SetupBoard(
      draft: pieces,
      orientation: bottom,
      tool: _tool,
      onChanged: change,
      ringed: unsure,
    );
    final hint = Text(switch (unsure.squares.map((it) => it.name).toList()..sort()) {
      _ when isEmpty => l10n.scanNothingInBox,
      [] => l10n.scanCompare,
      final names => l10n.scanUnsure(names.length, names.join(', ')),
    });
    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (problem case final problem? when !isEmpty)
          Semantics(container: true, liveRegion: true, child: Notice.warning(problem)),
        widget.actions(corrected),
      ],
    );
    final tools = [
      SetupTools(selected: _tool, onSelected: _choose),
      SetupOptions(draft: pieces, onChanged: change),
      ChoiceBar<Side>(
        choices: [
          (value: Side.white, label: l10n.scanWhiteAtBottom, icon: null),
          (value: Side.black, label: l10n.scanBlackAtBottom, icon: null),
        ],
        selected: bottom,
        onSelected: (bottom) => widget.onChanged(widget.draft.withBottom(bottom)),
      ),
    ];
    // What the tools paint on would otherwise not end where this does.
    Widget scroll(List<Widget> children, {EdgeInsets padding = EdgeInsets.zero}) => Material(
      type: MaterialType.transparency,
      child: SingleChildScrollView(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: children,
        ),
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

import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_colors.dart';
import 'package:rooklab/chessboard/board_view.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/settings/picture_choice.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// How boards look, with a board to see it on.
class BoardSettings extends ConsumerWidget {
  const BoardSettings({super.key});

  static const _previewSize = 208.0;

  /// From here on the preview is beside the settings.
  static const _minWidthForTwo = 560.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = ref.watch(boardColorsProvider);
    final pieces = ref.watch(pieceDesignProvider);

    final settings = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingTitle(l10n.boardColors, value: colors.label(l10n)),
        PictureChoice(
          choices: BoardColors.values,
          selected: colors,
          labelOf: (choice) => choice.label(l10n),
          onSelected: ref.read(boardColorsProvider.notifier).select,
          builder: _Squares.new,
        ),
        const SizedBox(height: 16),
        SettingTitle(l10n.pieces, value: pieces.label),
        PictureChoice(
          choices: PieceDesign.values,
          selected: pieces,
          labelOf: (choice) => choice.label,
          onSelected: ref.read(pieceDesignProvider.notifier).select,
          builder: (choice) => _Knight(choice, background: colors.dark),
        ),
        const SizedBox(height: 16),
        SettingTitle(l10n.moveSpeed),
        ChoiceBar(
          choices: [
            for (final speed in MoveSpeed.values)
              (value: speed, label: speed.label(l10n), icon: null),
          ],
          selected: ref.watch(moveSpeedProvider),
          onSelected: (speed) => unawaited(ref.read(moveSpeedProvider.notifier).select(speed)),
        ),
      ],
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= _minWidthForTwo
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(width: _previewSize, child: _Preview()),
                      const SizedBox(width: 24),
                      Expanded(child: settings),
                    ],
                  )
                : Column(
                    children: [
                      const SizedBox(width: _previewSize, child: _Preview()),
                      const SizedBox(height: 16),
                      settings,
                    ],
                  ),
          ),
        ),
        SwitchTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.coordinates),
          value: ref.watch(coordinatesProvider),
          onChanged: (isShown) => unawaited(ref.read(coordinatesProvider.notifier).select(isShown)),
        ),
      ],
    );
  }
}

/// A board that shows the settings. It plays a move when the speed changes, to show that too.
class _Preview extends ConsumerStatefulWidget {
  const _Preview();

  @override
  ConsumerState<_Preview> createState() => _PreviewState();
}

class _PreviewState extends ConsumerState<_Preview> {
  static final _opening = readGame(
    '1. e4 e5 2. Nf3 Nc6 3. Bb5 a6 4. Ba4 Nf6 5. O-O Be7 6. Re1 b5 7. Bb3 d6 8. c3 O-O',
  ).game.toEnd();

  Game _game = _opening.goTo(_opening.moves[4]);

  @override
  Widget build(BuildContext context) {
    ref.listen(
      moveSpeedProvider,
      (_, _) => setState(() => _game = _game.isAtEnd ? _game.toStart() : _game.forward()),
    );
    return ExcludeSemantics(
      child: BoardView(
        isSilent: true,
        position: _game.position,
        lastMove: _game.moves.lastOrNull?.onBoard,
        semanticLabel: '',
      ),
    );
  }
}

/// Four squares of a board.
class _Squares extends StatelessWidget {
  const _Squares(this.colors);

  final BoardColors colors;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (final row in [
        [colors.light, colors.dark],
        [colors.dark, colors.light],
      ])
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final color in row) Expanded(child: ColoredBox(color: color))],
          ),
        ),
    ],
  );
}

class _Knight extends StatelessWidget {
  const _Knight(this.design, {required this.background});

  final PieceDesign design;
  final Color background;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: background,
    child: Padding(
      padding: const EdgeInsets.all(2),
      child: Image(
        image: design.assets[PieceKind.whiteKnight]!,
        excludeFromSemantics: true,
        filterQuality: FilterQuality.medium,
      ),
    ),
  );
}

extension on BoardColors {
  String label(AppLocalizations l10n) => switch (this) {
    BoardColors.petrol => l10n.colorPetrol,
    BoardColors.walnut => l10n.colorWalnut,
    BoardColors.blue => l10n.colorBlue,
    BoardColors.green => l10n.colorGreen,
    BoardColors.plum => l10n.colorPlum,
    BoardColors.grey => l10n.colorGrey,
    BoardColors.marble => l10n.colorMarble,
    BoardColors.slate => l10n.colorSlate,
    BoardColors.sand => l10n.colorSand,
    BoardColors.cherry => l10n.colorCherry,
  };
}

extension on MoveSpeed {
  String label(AppLocalizations l10n) => switch (this) {
    MoveSpeed.instant => l10n.speedInstant,
    MoveSpeed.fast => l10n.speedFast,
    MoveSpeed.normal => l10n.speedNormal,
    MoveSpeed.slow => l10n.speedSlow,
  };
}

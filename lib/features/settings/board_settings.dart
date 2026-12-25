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
        _Title(l10n.boardColors, value: colors.label(l10n)),
        _Tiles(
          choices: BoardColors.values,
          selected: colors,
          labelOf: (choice) => choice.label(l10n),
          onSelected: ref.read(boardColorsProvider.notifier).select,
          builder: _Squares.new,
        ),
        const SizedBox(height: 16),
        _Title(l10n.pieces, value: pieces.label),
        _Tiles(
          choices: PieceDesign.values,
          selected: pieces,
          labelOf: (choice) => choice.label,
          onSelected: ref.read(pieceDesignProvider.notifier).select,
          builder: (choice) => _Knight(choice, background: colors.dark),
        ),
        const SizedBox(height: 16),
        _Title(l10n.moveSpeed),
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

class _Title extends StatelessWidget {
  const _Title(this.text, {this.value});

  final String text;

  /// The name of what is selected, where only pictures show it otherwise.
  final String? value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text.rich(
        TextSpan(
          text: text,
          style: theme.textTheme.titleMedium,
          children: [
            if (value case final value?)
              TextSpan(
                text: '  $value',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Pictures to choose from, all in one row.
class _Tiles<T> extends StatelessWidget {
  const _Tiles({
    required this.choices,
    required this.selected,
    required this.labelOf,
    required this.onSelected,
    required this.builder,
  });

  final List<T> choices;
  final T selected;
  final String Function(T choice) labelOf;
  final Future<void> Function(T choice) onSelected;
  final Widget Function(T choice) builder;

  static const _maxTileSize = 56.0;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      for (final choice in choices)
        Flexible(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxTileSize),
            child: _Tile(
              label: labelOf(choice),
              isSelected: choice == selected,
              onTap: () {
                unawaited(onSelected(choice));
                SelectionFeedback.give(context);
              },
              child: builder(choice),
            ),
          ),
        ),
    ],
  );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget child;

  static const _radius = BorderRadius.all(Radius.circular(12));

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    inMutuallyExclusiveGroup: true,
    selected: isSelected,
    // Also what screen readers say.
    child: Tooltip(
      message: label,
      child: InkWell(
        onTap: onTap,
        borderRadius: _radius,
        child: AspectRatio(
          aspectRatio: 1,
          child: Container(
            margin: const EdgeInsets.all(2),
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              borderRadius: _radius,
              border: Border.all(
                color: isSelected ? Theme.of(context).colorScheme.primary : Colors.transparent,
                width: 2,
              ),
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(6)),
              child: child,
            ),
          ),
        ),
      ),
    ),
  );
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

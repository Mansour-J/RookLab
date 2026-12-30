import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show PieceKind;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/chessboard/board_background.dart';
import 'package:rooklab/chessboard/board_design.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/settings/board_preview.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// All boards and all pieces, next to a board that shows them at once.
class BoardGallery extends ConsumerStatefulWidget {
  const BoardGallery({super.key, required this.showsPieces});

  /// Whether it opens with the pieces.
  final bool showsPieces;

  static const path = '/settings/board/designs';
  static const piecesPath = '$path?show=pieces';

  @override
  ConsumerState<BoardGallery> createState() => _BoardGalleryState();
}

class _BoardGalleryState extends ConsumerState<BoardGallery> {
  /// From here on the board is beside the choices.
  static const _minWidthForTwo = 640.0;

  /// Where all groups of boards leave enough room for the boards.
  static const _minHeightForAll = 400.0;

  late bool _showsPieces = widget.showsPieces;
  BoardGroup? _group;

  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _show(VoidCallback change) {
    setState(change);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _surprise() {
    final random = math.Random();
    T other<T>(List<T> all, T current) {
      final others = all.where((one) => one != current).toList();
      return others[random.nextInt(others.length)];
    }

    SelectionFeedback.give(context);
    unawaited(
      ref
          .read(boardDesignProvider.notifier)
          .select(other(BoardDesign.values, ref.read(boardDesignProvider))),
    );
    unawaited(
      ref
          .read(pieceDesignProvider.notifier)
          .select(other(PieceDesign.values, ref.read(pieceDesignProvider))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final board = ref.watch(boardDesignProvider);
    final pieces = ref.watch(pieceDesignProvider);
    final hasBorder = ref.watch(boardBorderProvider);

    final choice = Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: ChoiceBar(
        choices: [
          (value: false, label: l10n.boards, icon: Icons.grid_on_outlined),
          (value: true, label: l10n.pieces, icon: Icons.extension_outlined),
        ],
        selected: _showsPieces,
        onSelected: (showsPieces) => _show(() => _showsPieces = showsPieces),
      ),
    );
    final gallery = Expanded(
      child: Scrollbar(
        controller: _scroll,
        child: CustomScrollView(
          key: ValueKey(_showsPieces),
          controller: _scroll,
          slivers: [
            if (_showsPieces)
              for (final MapEntry(key: family, value: designs) in PieceDesign.families.entries)
                ..._section(family, [for (final design in designs) _PieceTile(design)])
            else
              for (final group in BoardGroup.values)
                if (_group == null || _group == group)
                  ..._section(group.label(l10n), [
                    for (final design in BoardDesign.values)
                      if (design.group == group) _BoardTile(design),
                  ]),
            const SliverPadding(padding: EdgeInsets.only(bottom: 24)),
          ],
        ),
      ),
    );

    return PageFrame(
      leading: const BackButton(),
      title: Text(l10n.boardAndPieces),
      actions: [
        IconButton(
          tooltip: l10n.boardBorder,
          isSelected: hasBorder,
          onPressed: () {
            SelectionFeedback.give(context);
            unawaited(ref.read(boardBorderProvider.notifier).select(!hasBorder));
          },
          icon: const Icon(Icons.crop_free),
          selectedIcon: const Icon(Icons.filter_frames_outlined),
        ),
        IconButton(tooltip: l10n.surpriseMe, onPressed: _surprise, icon: const Icon(Icons.shuffle)),
      ],
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isWide = constraints.maxWidth >= _minWidthForTwo;
            final caption = Text(
              '${board.labelIn(l10n)} · ${pieces.label}',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodyMedium,
            );
            final choices = [
              choice,
              if (!_showsPieces)
                _GroupBar(
                  // Several rows of them would leave no room for the boards on a phone that is held sideways.
                  isWrapped:
                      isWide &&
                      constraints.maxHeight >=
                          MediaQuery.textScalerOf(context).scale(_minHeightForAll),
                  selected: _group,
                  onSelected: (group) => _show(() => _group = group),
                ),
              gallery,
            ];
            if (isWide) {
              return Row(
                children: [
                  SizedBox(
                    width: math.min(constraints.maxWidth * 0.42, 520),
                    child: Align(
                      alignment: Alignment.topCenter,
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            ConstrainedBox(
                              constraints: BoxConstraints(
                                maxWidth: math.max(160, constraints.maxHeight - 200),
                              ),
                              child: const BoardPreview(),
                            ),
                            const SizedBox(height: 12),
                            caption,
                            const SizedBox(height: 8),
                            const BoardSwitches(),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(child: Column(children: choices)),
                ],
              );
            }
            final size = math.min(constraints.maxWidth - 32, constraints.maxHeight * 0.36);
            return Column(
              children: [
                SizedBox(width: size, child: const BoardPreview()),
                Padding(padding: const EdgeInsets.fromLTRB(16, 8, 16, 0), child: caption),
                ...choices,
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _section(String title, List<Widget> tiles) => [
    SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Semantics(
          header: true,
          child: Text(title, style: Theme.of(context).textTheme.titleMedium),
        ),
      ),
    ),
    SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      sliver: SliverGrid(
        gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 112,
          mainAxisExtent: 98 + MediaQuery.textScalerOf(context).scale(18),
        ),
        delegate: SliverChildListDelegate(tiles),
      ),
    ),
  ];
}

/// Leaves only one group of boards.
class _GroupBar extends StatelessWidget {
  const _GroupBar({required this.isWrapped, required this.selected, required this.onSelected});

  /// Where there is room for all of them. Otherwise they are in a row to swipe through.
  final bool isWrapped;
  final BoardGroup? selected;
  final ValueChanged<BoardGroup?> onSelected;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final chips = [
      for (final group in [null, ...BoardGroup.values])
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: ChoiceChip(
            label: Text(group?.label(l10n) ?? l10n.allBoards),
            selected: group == selected,
            onSelected: (_) => onSelected(group),
          ),
        ),
    ];
    const padding = EdgeInsets.symmetric(horizontal: 12);
    return isWrapped
        ? Padding(
            padding: padding,
            child: Wrap(alignment: WrapAlignment.center, children: chips),
          )
        : SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: padding,
            child: Row(children: chips),
          );
  }
}

class _BoardTile extends ConsumerWidget {
  const _BoardTile(this.design);

  final BoardDesign design;

  static const _rim = 5.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _Tile(
    label: design.labelIn(AppLocalizations.of(context)),
    isSelected: ref.watch(boardDesignProvider) == design,
    onTap: () => ref.read(boardDesignProvider.notifier).select(design),
    child: Stack(
      children: [
        Positioned.fill(child: BoardRim(design, width: _rim)),
        Positioned.fill(
          child: Padding(padding: const EdgeInsets.all(_rim), child: BoardBackground(design)),
        ),
      ],
    ),
  );
}

class _PieceTile extends ConsumerWidget {
  const _PieceTile(this.design);

  final PieceDesign design;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final board = ref.watch(boardDesignProvider);
    Widget square(PieceKind kind, Color color) => Expanded(
      child: ColoredBox(
        color: color,
        child: Image(
          image: ResizeImage(design.assets[kind]!, width: 96, policy: ResizeImagePolicy.fit),
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
        ),
      ),
    );
    return _Tile(
      name: design.label,
      label: design.variant ?? AppLocalizations.of(context).originalPieces,
      isSelected: ref.watch(pieceDesignProvider) == design,
      onTap: () => ref.read(pieceDesignProvider.notifier).select(design),
      child: Column(
        children: [
          for (final row in [
            [square(PieceKind.whiteKing, board.light), square(PieceKind.blackKnight, board.dark)],
            [square(PieceKind.blackQueen, board.dark), square(PieceKind.whiteKnight, board.light)],
          ])
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: row),
            ),
        ],
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.child,
    this.name,
  });

  final String label;

  /// What screen readers say, if the [label] is not enough.
  final String? name;
  final bool isSelected;
  final Future<void> Function() onTap;
  final Widget child;

  static const _radius = BorderRadius.all(Radius.circular(12));

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      inMutuallyExclusiveGroup: true,
      selected: isSelected,
      child: Tooltip(
        message: name ?? label,
        child: InkWell(
          onTap: () {
            SelectionFeedback.give(context);
            unawaited(onTap());
          },
          borderRadius: _radius,
          child: ExcludeSemantics(
            child: Column(
              children: [
                Container(
                  width: 88,
                  height: 88,
                  margin: const EdgeInsets.only(top: 2),
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    borderRadius: _radius,
                    border: Border.all(
                      color: isSelected ? theme.colorScheme.primary : Colors.transparent,
                      width: 3,
                    ),
                  ),
                  child: RepaintBoundary(
                    child: ClipRRect(
                      borderRadius: const BorderRadius.all(Radius.circular(6)),
                      child: child,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: isSelected
                        ? theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.primary,
                          )
                        : theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What else there is to say about how boards look.
class BoardSwitches extends ConsumerWidget {
  const BoardSwitches({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Column(
      children: [
        for (final (title, setting) in [
          (l10n.boardBorder, boardBorderProvider),
          (l10n.coordinates, coordinatesProvider),
        ])
          SwitchTile(
            contentPadding: EdgeInsets.zero,
            title: Text(title),
            value: ref.watch(setting),
            onChanged: (isShown) => unawaited(ref.read(setting.notifier).select(isShown)),
          ),
      ],
    );
  }
}

extension BoardLabel on BoardDesign {
  String labelIn(AppLocalizations l10n) =>
      label ??
      switch (name) {
        'petrol' => l10n.colorPetrol,
        'walnut' => l10n.colorWalnut,
        'blue' => l10n.colorBlue,
        'green' => l10n.colorGreen,
        'plum' => l10n.colorPlum,
        'grey' => l10n.colorGrey,
        'marble' => l10n.colorMarble,
        'slate' => l10n.colorSlate,
        'sand' => l10n.colorSand,
        'cherry' => l10n.colorCherry,
        _ => name,
      };
}

extension on BoardGroup {
  String label(AppLocalizations l10n) => switch (this) {
    BoardGroup.rooklab => 'RookLab',
    BoardGroup.wood => l10n.boardsWood,
    BoardGroup.leather => l10n.boardsLeather,
    BoardGroup.clouds => l10n.boardsClouds,
    BoardGroup.ground => l10n.boardsGround,
    BoardGroup.patterns => l10n.boardsPatterns,
    BoardGroup.colors => l10n.boardsColors,
    BoardGroup.single => l10n.boardsSingle,
    BoardGroup.gradients => l10n.boardsGradients,
    BoardGroup.halloween => l10n.boardsHalloween,
  };
}

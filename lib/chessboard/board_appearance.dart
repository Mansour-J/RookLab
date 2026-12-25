import 'package:flutter/widgets.dart';
import 'package:rooklab/chessboard/board_colors.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

// How the user wants boards to look. Every board in the app follows these by itself.

final boardColorsProvider = SettingProvider<BoardColors>(
  () => Setting(
    PreferenceKey.boardColors,
    choices: BoardColors.values.asNameMap(),
    fallback: BoardColors.petrol,
  ),
);

final pieceDesignProvider = SettingProvider<PieceDesign>(PieceDesignSetting.new);

/// Whether the rows and columns are named along the edge of the board.
final coordinatesProvider = SettingProvider<bool>(
  () => Setting(
    PreferenceKey.coordinates,
    choices: const {'shown': true, 'hidden': false},
    fallback: true,
  ),
);

final moveSpeedProvider = SettingProvider<MoveSpeed>(
  () => Setting(
    PreferenceKey.moveSpeed,
    choices: MoveSpeed.values.asNameMap(),
    fallback: MoveSpeed.normal,
  ),
);

/// How fast a piece glides to its new square.
enum MoveSpeed {
  instant(Duration.zero),
  fast(Duration(milliseconds: 110)),
  normal(Motion.standard),
  slow(Duration(milliseconds: 450));

  const MoveSpeed(this.duration);

  final Duration duration;
}

/// Changes to other pieces as soon as their images are there, so that the board is never empty.
class PieceDesignSetting extends Setting<PieceDesign> {
  PieceDesignSetting()
    : super(
        PreferenceKey.pieceDesign,
        choices: PieceDesign.values.asNameMap(),
        fallback: PieceDesign.merida,
      );

  late PieceDesign _wanted;

  @override
  Future<void> select(PieceDesign choice) async {
    _wanted = choice;
    await choice.load();
    if (!ref.mounted) return;

    final previous = state;
    if (choice == _wanted) await super.select(choice);
    // Something may still be drawn with the old images until the next frame is there.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!ref.mounted) return;
      final unused = {previous, choice}.difference({state, _wanted});
      for (final design in unused) {
        design.unload();
      }
    });
  }
}

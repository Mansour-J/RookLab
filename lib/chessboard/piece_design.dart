import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:dartchess/dartchess.dart' show PieceKind;
import 'package:flutter/widgets.dart';
import 'package:rooklab/chessboard/sharechess.dart';

/// The pieces to choose from.
///
/// This is the only place that refers to artwork from chessground. The package names many more piece
/// sets than we ship, because some have no clear licence, and naming one that is not there fails at run
/// time. See `tool/vendor_chessground.dart`. The others come from ShareChess, through
/// `tool/import_sharechess.py`.
class PieceDesign {
  const PieceDesign(this.name, this.family, {this.variant}) : _inPackage = null;

  const PieceDesign._inPackage(this.name, this.family, PieceAssets assets)
    : variant = null,
      _inPackage = assets;

  static const cburnett = PieceDesign._inPackage('cburnett', 'Cburnett', PieceSet.cburnettAssets);
  static const merida = PieceDesign._inPackage('merida', 'Merida', PieceSet.meridaAssets);
  static const kosal = PieceDesign._inPackage('kosal', 'Kosal', PieceSet.kosalAssets);
  static const staunty = PieceDesign._inPackage('staunty', 'Staunty', PieceSet.stauntyAssets);
  static const monarchy = PieceDesign._inPackage('monarchy', 'Monarchy', PieceSet.monarchyAssets);
  static const celtic = PieceDesign._inPackage('celtic', 'Celtic', PieceSet.celticAssets);

  static const inPackage = [cburnett, merida, kosal, staunty, monarchy, celtic];

  static const values = [...inPackage, ...sharechessPieces];

  /// The designs that differ only in their colours, by the name that they share.
  static final Map<String, List<PieceDesign>> families = () {
    final families = <String, List<PieceDesign>>{};
    for (final design in values) {
      (families[design.family] ??= []).add(design);
    }
    return families;
  }();

  /// What it is stored under. Changing one loses the setting for everybody who chose it.
  final String name;

  /// These are proper names, so there is nothing to translate.
  final String family;

  /// The colours, if they are not those that the designer chose.
  final String? variant;

  String get label => variant == null ? family : '$family, $variant';

  final PieceAssets? _inPackage;

  PieceAssets get assets => _inPackage ?? (_assets[name] ??= _ownAssets);

  static final _assets = <String, PieceAssets>{};

  PieceAssets get _ownAssets => {
    for (final kind in PieceKind.values)
      kind: AssetImage('assets/pieces/${name}_${_fileNameOf(kind)}.webp'),
  };

  static String _fileNameOf(PieceKind kind) => switch (kind) {
    PieceKind.whitePawn => 'wP',
    PieceKind.whiteKnight => 'wN',
    PieceKind.whiteBishop => 'wB',
    PieceKind.whiteRook => 'wR',
    PieceKind.whiteQueen => 'wQ',
    PieceKind.whiteKing => 'wK',
    PieceKind.blackPawn => 'bP',
    PieceKind.blackKnight => 'bN',
    PieceKind.blackBishop => 'bB',
    PieceKind.blackRook => 'bR',
    PieceKind.blackQueen => 'bQ',
    PieceKind.blackKing => 'bK',
  };

  /// Loads the images. A board that needs them earlier is empty until they are there.
  Future<void> load() {
    final view = WidgetsBinding.instance.platformDispatcher.implicitView;
    // The images hold 128 pixels per unit of pixel ratio. A square can be larger than that on a big
    // monitor, which usually has a ratio of 1.
    final pixelRatio = math.max(2.0, view?.devicePixelRatio ?? 1);
    return ChessgroundImages.instance.loadAll(assets, devicePixelRatio: pixelRatio);
  }

  /// Frees the memory that the images take, which is several megabytes.
  void unload() => assets.values.forEach(ChessgroundImages.instance.evict);
}

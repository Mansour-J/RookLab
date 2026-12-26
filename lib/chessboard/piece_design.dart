import 'dart:math' as math;

import 'package:chessground/chessground.dart';
import 'package:flutter/widgets.dart';

/// The pieces to choose from.
///
/// This is the only place that refers to artwork from chessground. The package names many more piece
/// sets than we ship, because some have no clear licence, and naming one that is not there fails at run
/// time. See `tool/vendor_chessground.dart`.
enum PieceDesign {
  cburnett('Cburnett', PieceSet.cburnettAssets),
  merida('Merida', PieceSet.meridaAssets),
  kosal('Kosal', PieceSet.kosalAssets),
  staunty('Staunty', PieceSet.stauntyAssets),
  monarchy('Monarchy', PieceSet.monarchyAssets),
  celtic('Celtic', PieceSet.celticAssets);

  const PieceDesign(this.label, this.assets);

  /// A proper name, so there is nothing to translate.
  final String label;

  final PieceAssets assets;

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

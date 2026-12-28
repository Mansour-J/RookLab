import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chessboard/piece_design.dart';
import 'package:rooklab/design/theme.dart';

/// Runs before the tests in every file of this folder.
///
/// Flutter's test font is far wider than ours, so with it text would seem to overflow that fits in
/// the app.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  await Future.wait([
    _loadFont(AppTheme.fontFamily, 'assets/fonts/AtkinsonHyperlegibleNext-Variable.ttf'),
    _loadFont('RookLabFigurines', 'assets/fonts/RookLabFigurines.ttf'),
    _loadFont('MaterialIcons', 'fonts/MaterialIcons-Regular.otf'),
    PieceDesign.cburnett.load(),
  ]);
  await testMain();
}

Future<void> _loadFont(String family, String asset) =>
    (FontLoader(family)..addFont(rootBundle.load(asset))).load();

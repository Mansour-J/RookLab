import 'dart:ui' as ui;

import 'package:rooklab/scanner/found_board.dart';

/// A picture, and the boards that were found in it.
typedef ScannedPicture = ({ui.Image image, List<FoundBoard> boards});

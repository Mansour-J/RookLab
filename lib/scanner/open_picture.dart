import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the page that finds the boards in a picture, which is the content of its [file]. Overridden in
/// `app/connections.dart`.
final openPictureProvider = Provider<void Function(Uint8List file)>(
  (ref) => throw StateError('openPictureProvider has no value until the app overrides it.'),
);

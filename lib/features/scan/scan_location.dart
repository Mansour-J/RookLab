import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The address of the page that finds boards in pictures.
const scanLocation = '/training/scan';

/// The content of a file that came from elsewhere, until the page looks at it.
final arrivedPictureProvider = NotifierProvider<ArrivedPicture, Uint8List?>(ArrivedPicture.new);

class ArrivedPicture extends Notifier<Uint8List?> {
  @override
  Uint8List? build() => null;

  void put(Uint8List file) => state = file;

  /// A large file need not stay in memory.
  void clear() => state = null;
}

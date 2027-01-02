import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/scanner/open_picture.dart';

/// The address of the page that finds boards in pictures. Much leads there.
const scanLocation = '/training/scan';

/// Opens the picture on the clipboard. Returns whether there is one. If there is a text as well, as from Excel, that says
/// more.
final openPastedPictureProvider = Provider<Future<bool> Function()>(
  (ref) => () async {
    try {
      if (await Clipboard.hasStrings()) return false;
      final file = await ref.read(pictureChannelProvider).paste();
      if (file == null) return false;
      ref.read(openPictureProvider)(file);
      return true;
    } on PlatformException {
      // On Windows, only one program at a time can use the clipboard.
      return false;
    } on FileSystemException {
      // A file that was copied can be gone.
      return false;
    }
  },
);

import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

/// Lets the user take a photo with the camera app of the system, so that this app needs no permission for it. Returns
/// the content of the file, or null if they take none. Null where there is no such app. Tests replace it.
final takePhotoProvider = Provider<Future<Uint8List?> Function()?>(
  (ref) => _isPhone ? () => _pick(ImageSource.camera) : null,
);

/// Lets the user choose a picture, and returns what is in its file, or null if they choose none. Tests replace it.
final choosePictureProvider = Provider<Future<Uint8List?> Function()>(
  // The system shows the pictures, and this app gets only the one that the user chooses.
  (ref) => _isPhone ? () => _pick(ImageSource.gallery) : _openFile,
);

/// A photo that was taken while Android had closed this app to have enough memory for the camera. Null if there is none.
/// Tests replace it.
final lostPhotoProvider = Provider<Future<Uint8List?> Function()>(
  (ref) => () async {
    if (defaultTargetPlatform != TargetPlatform.android) return null;
    final file = (await ImagePicker().retrieveLostData()).file;
    return file == null ? null : _takeOut(file);
  },
);

bool get _isPhone =>
    const {TargetPlatform.android, TargetPlatform.iOS}.contains(defaultTargetPlatform);

Future<Uint8List?> _pick(ImageSource source) async {
  // With everything that a photo can say, iOS would ask for a permission.
  final file = await ImagePicker().pickImage(source: source, requestFullMetadata: false);
  return file == null ? null : _takeOut(file);
}

/// Reads the copy that was made for this app, and leaves nothing behind.
Future<Uint8List> _takeOut(XFile copy) async {
  final bytes = await copy.readAsBytes();
  try {
    await File(copy.path).delete();
  } on FileSystemException {
    // The system cleans up there too.
  }
  return bytes;
}

Future<Uint8List?> _openFile() async {
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'PNG, JPEG, WebP, GIF, BMP',
        extensions: ['png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'],
      ),
    ],
  );
  return file?.readAsBytes();
}

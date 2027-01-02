import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:rooklab/pictures/picture_sources.dart';

/// The camera and the photos of a phone.
class _Photos extends ImagePickerPlatform {
  /// The copy that the system makes for the app. Null if the user chooses nothing.
  String? copy;

  /// Whether the copy is gone as soon as the app has its content.
  bool isReadAlready = false;

  final asked = <ImageSource>[];

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    // Otherwise iOS would ask the user for a permission.
    expect(options.requestFullMetadata, isFalse);
    asked.add(source);
    if (copy == null) return null;
    if (!isReadAlready) return XFile(copy!);
    final file = File(copy!);
    final bytes = file.readAsBytesSync();
    file.deleteSync();
    return XFile.fromData(bytes, path: copy);
  }

  @override
  Future<LostDataResponse> getLostData() async => copy == null
      ? LostDataResponse.empty()
      : LostDataResponse(file: XFile(copy!), type: RetrieveType.image);
}

/// The dialog of a computer.
class _Dialogs extends FileSelectorPlatform {
  String? chosen;
  List<XTypeGroup>? types;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    types = acceptedTypeGroups;
    return chosen == null ? null : XFile(chosen!);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Photos photos;
  late _Dialogs dialogs;
  late File file;
  late ProviderContainer container;

  setUp(() {
    final folder = Directory.systemTemp.createTempSync('rooklab_test_');
    file = File('${folder.path}/picture.png')..writeAsBytesSync([1, 2, 3]);
    final (photosBefore, dialogsBefore) = (
      ImagePickerPlatform.instance,
      FileSelectorPlatform.instance,
    );
    ImagePickerPlatform.instance = photos = _Photos();
    FileSelectorPlatform.instance = dialogs = _Dialogs();
    container = ProviderContainer();
    addTearDown(() {
      container.dispose();
      ImagePickerPlatform.instance = photosBefore;
      FileSelectorPlatform.instance = dialogsBefore;
      debugDefaultTargetPlatformOverride = null;
      folder.deleteSync(recursive: true);
    });
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('${platform.name} takes and shows photos, and no copy is left', () async {
      debugDefaultTargetPlatformOverride = platform;
      final take = container.read(takePhotoProvider)!;
      final choose = container.read(choosePictureProvider);
      expect(await take(), isNull);
      expect(await choose(), isNull);

      photos.copy = file.path;
      expect(await take(), [1, 2, 3]);
      expect(file.existsSync(), isFalse);
      file.writeAsBytesSync([4, 5, 6]);
      expect(await choose(), [4, 5, 6]);
      expect(file.existsSync(), isFalse);
      expect(photos.asked, [
        ImageSource.camera,
        ImageSource.gallery,
        ImageSource.camera,
        ImageSource.gallery,
      ]);
    });
  }

  test('a copy that cannot be deleted does no harm', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    photos.copy = file.path;
    // The system was faster.
    photos.isReadAlready = true;
    expect(await container.read(choosePictureProvider)(), [1, 2, 3]);
  });

  test('Android gives back a photo that was taken while the app was closed', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final lost = container.read(lostPhotoProvider);
    expect(await lost(), isNull);
    photos.copy = file.path;
    expect(await lost(), [1, 2, 3]);

    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(await lost(), isNull, reason: 'only Android closes the app for the camera');
  });

  test('a computer opens a file, and leaves it where it is', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    expect(container.read(takePhotoProvider), isNull);
    final choose = container.read(choosePictureProvider);
    expect(await choose(), isNull);
    dialogs.chosen = file.path;
    expect(await choose(), [1, 2, 3]);
    expect(dialogs.types!.single.extensions, containsAll(['png', 'jpg', 'webp']));
    expect(file.existsSync(), isTrue);
  });
}

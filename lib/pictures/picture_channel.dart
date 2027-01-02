import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/scanner/picture.dart';

/// What the system does with pictures. The other side is in Pictures.kt, AppDelegate.swift, MainFlutterWindow.swift, and
/// in pictures.cpp and pictures.cc.
class PictureChannel {
  const PictureChannel();

  static const _channel = MethodChannel('app.rooklab/pictures');

  /// The picture on the clipboard, as the content of a file. Null if there is none.
  Future<Uint8List?> paste() async => _contentOf(await _channel.invokeMapMethod('paste'));

  /// Puts a [png] on the clipboard. Returns whether that was possible.
  Future<bool> copy(Uint8List png) async {
    // Windows also wants it as most programs there know it.
    final picture = Platform.isWindows ? await Picture.read(png) : null;
    final isDone = await _channel.invokeMethod<bool>('copy', {
      'png': png,
      if (picture != null) ...{'pixels': picture.pixels, 'width': picture.width},
    });
    return isDone ?? false;
  }

  /// Lets the user choose an app or a person to give a [png] to.
  Future<void> share(Uint8List png, {required String name}) =>
      _channel.invokeMethod('share', {'png': png, 'name': name});

  /// What is on each screen, without the window of this app.
  Future<List<Picture>> captureScreens() async {
    final screens = await _channel.invokeListMethod<Map<Object?, Object?>>('screens') ?? const [];
    return [
      for (final screen in screens)
        if (screen case {
          'width': final int width,
          'height': final int height,
          'pixels': final Uint8List pixels,
        })
          await _shrink(pixels, width, height),
    ];
  }

  /// A file that another app has given to this one, or that was dropped on its window, since this was called last. Null
  /// if there is none.
  Future<Uint8List?> take() async => _contentOf(await _channel.invokeMapMethod('take'));

  /// Calls [onArrival] whenever there is something to [take], until it is called with null.
  void listen(void Function()? onArrival) => _channel.setMethodCallHandler(
    onArrival == null
        ? null
        : (call) async {
            if (call.method == 'arrive') onArrival();
          },
  );

  /// No picture is as large as this, but a film is.
  static const _largestFile = 200 * 1024 * 1024;

  /// A system gives the content of a file, or says where it is. What is too large comes back empty.
  static Future<Uint8List?> _contentOf(Map<String, Object?>? file) async {
    switch (file) {
      case {'bytes': final Uint8List bytes}:
        return bytes;
      case {'path': final String path}:
        final file = File(path);
        return await file.length() > _largestFile ? Uint8List(0) : await file.readAsBytes();
      default:
        return null;
    }
  }

  /// A screen can have many more pixels than a [Picture] should have. They come as blue, green, red and opacity.
  static Future<Picture> _shrink(Uint8List pixels, int width, int height) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(pixels);
    final descriptor = ui.ImageDescriptor.raw(
      buffer,
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.bgra8888,
    );
    final scale = math.min(1, Picture.longestSide / math.max(width, height));
    final codec = await descriptor.instantiateCodec(
      targetWidth: (width * scale).round(),
      targetHeight: (height * scale).round(),
    );
    final image = (await codec.getNextFrame()).image;
    final bytes = (await image.toByteData())!;
    final picture = Picture(
      width: image.width,
      height: image.height,
      pixels: bytes.buffer.asUint8List(bytes.offsetInBytes, bytes.lengthInBytes),
    );
    image.dispose();
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
    return picture;
  }
}

/// Tests replace it.
final pictureChannelProvider = Provider<PictureChannel>((ref) => const PictureChannel());

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/pictures/picture_sources.dart';
import 'package:rooklab/scanner/open_picture.dart';

/// Opens the pictures that come from outside: those that another app shares with this one, and those that are dropped on
/// the window.
class PictureReceiver extends ConsumerStatefulWidget {
  const PictureReceiver({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<PictureReceiver> createState() => _PictureReceiverState();
}

class _PictureReceiverState extends ConsumerState<PictureReceiver> {
  @override
  void initState() {
    super.initState();
    final channel = ref.read(pictureChannelProvider)..listen(() => unawaited(_take()));
    // The app may have been opened with one.
    unawaited(_take(orElse: ref.read(lostPhotoProvider)));
    _stop = () => channel.listen(null);
  }

  late final VoidCallback _stop;

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  Future<void> _take({Future<Uint8List?> Function()? orElse}) async {
    Uint8List? file;
    try {
      file = await ref.read(pictureChannelProvider).take() ?? await orElse?.call();
    } on Exception {
      // The other app may have closed in the meantime, or the file is gone. An empty one says so on the page.
      file = Uint8List(0);
    }
    if (file != null && mounted) ref.read(openPictureProvider)(file);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

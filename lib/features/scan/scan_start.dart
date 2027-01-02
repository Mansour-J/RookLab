import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/entry_tile.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/pictures/picture_sources.dart';

/// All ways to get a picture that there are on this device.
class ScanStart extends ConsumerWidget {
  const ScanStart({
    super.key,
    required this.scroll,
    required this.problem,
    required this.onPhoto,
    required this.onFile,
    required this.onPaste,
    required this.onScreen,
  });

  final ScrollController scroll;

  /// Why there is no picture yet.
  final String? problem;

  final void Function(Future<Uint8List?> Function() take) onPhoto;
  final void Function(Future<Uint8List?> Function() choose) onFile;
  final VoidCallback onPaste;
  final VoidCallback onScreen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final platform = Theme.of(context).platform;
    final isPhone = platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    final takePhoto = ref.watch(takePhotoProvider);
    EntryTile way(IconData icon, Accent accent, String title, String text, VoidCallback onTap) =>
        EntryTile(
          icon: icon,
          accent: accent,
          title: title,
          text: text,
          hasArrow: true,
          onTap: onTap,
        );
    return ListView(
      controller: scroll,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
      children: [
        Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: Text(l10n.scanIntro)),
        if (problem case final problem?)
          Semantics(container: true, liveRegion: true, child: Notice.error(problem)),
        const SizedBox(height: 16),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            if (takePhoto != null)
              way(
                Icons.photo_camera_outlined,
                Accent.blue,
                l10n.scanTakePhoto,
                l10n.scanTakePhotoText,
                () => onPhoto(takePhoto),
              ),
            // No other system lets an app look at the whole screen without asking for a lot.
            if (platform == TargetPlatform.windows)
              way(
                Icons.screenshot_monitor,
                Accent.blue,
                l10n.scanScreen,
                l10n.scanScreenText,
                onScreen,
              ),
            way(
              Icons.image_outlined,
              Accent.green,
              l10n.scanChoosePicture,
              isPhone ? l10n.scanChoosePictureText : l10n.scanChooseFileText,
              () => onFile(ref.read(choosePictureProvider)),
            ),
            way(Icons.content_paste, Accent.amber, l10n.scanPaste, l10n.scanPasteText, onPaste),
          ],
        ),
        const SizedBox(height: 16),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            [
              if (isPhone) l10n.scanShareHint else l10n.scanDropHint,
              if (!isPhone && platform != TargetPlatform.windows) l10n.scanScreenshotHint,
            ].join(' '),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

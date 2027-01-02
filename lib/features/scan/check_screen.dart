import 'dart:async';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/features/scan/check_board.dart';
import 'package:rooklab/features/scan/flat_board.dart';
import 'package:rooklab/features/scan/scanned_board.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';

/// Lets the user correct a board for another page, which gets the [CorrectedBoard].
class CheckScreen extends StatefulWidget {
  const CheckScreen({super.key, required this.picture, required this.found});

  final Picture picture;
  final FoundBoard found;

  @override
  State<CheckScreen> createState() => _CheckScreenState();
}

class _CheckScreenState extends State<CheckScreen> {
  ui.Image? _image;
  late var _draft = BoardDraft.of(widget.found);

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final image = await imageOf(widget.picture);
    if (!mounted) return image.dispose();
    setState(() => _image = image);
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PageFrame(
      leading: const BackButton(),
      title: Text(l10n.scanCheck),
      body: SafeArea(
        child: switch (_image) {
          null => const SizedBox(),
          final image => CheckBoard(
            image: image,
            corners: widget.found.corners,
            draft: _draft,
            onChanged: (draft) => setState(() => _draft = draft),
            actions: (board) => FilledButton.icon(
              onPressed: board == null ? null : () => Navigator.pop(context, board),
              icon: const Icon(Icons.check),
              label: Text(l10n.scanUse),
            ),
          ),
        },
      ),
    );
  }
}

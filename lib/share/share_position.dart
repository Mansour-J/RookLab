import 'dart:async';
import 'dart:ui' as ui;

import 'package:chessground/chessground.dart' show PieceAssets;
import 'package:dartchess/dartchess.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/form_dialog.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/copy_text.dart';
import 'package:rooklab/notation/position_words.dart';
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/share/open_or_copy.dart';
import 'package:rooklab/share/other_sites.dart';
import 'package:rooklab/share/position_picture.dart';
import 'package:rooklab/storage/files.dart';
import 'package:rooklab/training/openings.dart';

/// Lets the user give the position that a [game] has come to to others: as a picture, as text, or on another site.
/// Nothing leaves the device before they choose one of these.
Future<void> showShareDialog(BuildContext context, Game game, Side orientation) =>
    showDialog(context: context, builder: (_) => _ShareDialog(game, orientation));

class _ShareDialog extends ConsumerStatefulWidget {
  const _ShareDialog(this.game, this.orientation);

  final Game game;
  final Side orientation;

  @override
  ConsumerState<_ShareDialog> createState() => _ShareDialogState();
}

class _ShareDialogState extends ConsumerState<_ShareDialog> {
  late Side _bottom = widget.orientation;
  var _hasTurn = true;
  var _hasFen = false;

  /// Empty until they are loaded.
  Map<PieceKind, ui.Image> _pieces = const {};

  Position get _position => widget.game.position;

  @override
  void initState() {
    super.initState();
    unawaited(_load(ref.read(pieceDesignProvider).assets));
  }

  Future<void> _load(PieceAssets assets) async {
    final pieces = await loadLargePieces(assets);
    if (mounted) {
      setState(() => _pieces = pieces);
    } else {
      _dispose(pieces);
    }
  }

  @override
  void dispose() {
    _dispose(_pieces);
    super.dispose();
  }

  static void _dispose(Map<PieceKind, ui.Image> pieces) {
    for (final image in pieces.values) {
      image.dispose();
    }
  }

  /// Does something with the picture. If that worked, the dialog closes and says that it is [done].
  Future<void> _give(
    PositionPicture picture,
    Future<bool> Function(Uint8List png) give, {
    String? done,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    String? message;
    try {
      if (await give(await picture.toPng())) message = done;
    } on Exception {
      message = l10n.sharePictureFailed;
    }
    if (message == null || !mounted) return;
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final platform = Theme.of(context).platform;
    final isPhone = platform == TargetPlatform.android || platform == TargetPlatform.iOS;
    final scheme = ref.watch(boardDesignProvider).scheme;
    final channel = ref.watch(pictureChannelProvider);
    final opening = ref.watch(openingBookProvider).value?.nameOf(widget.game)?.name;
    final picture = PositionPicture(
      board: _position.board,
      orientation: _bottom,
      light: scheme.lightSquare,
      dark: scheme.darkSquare,
      pieces: _pieces,
      turn: _hasTurn
          ? (
              side: _position.turn,
              text: _position.turn == Side.white ? l10n.whiteToMove : l10n.blackToMove,
            )
          : null,
      fen: _hasFen ? _position.fen : null,
    );
    const pictureName = 'position.png';

    Widget button(IconData icon, String label, VoidCallback? onPressed) =>
        OutlinedButton.icon(onPressed: onPressed, icon: Icon(icon), label: Text(label));

    // Before that, the board would be empty.
    VoidCallback? withPieces(Future<void> Function() action) =>
        _pieces.isEmpty ? null : () => unawaited(action());

    // What it has to say would be behind the dialog.
    VoidCallback thenClose(Future<void> Function() action) => () {
      unawaited(action());
      Navigator.pop(context);
    };
    Widget group(List<Widget> buttons) => Wrap(spacing: 8, runSpacing: 8, children: buttons);

    return FormDialog(
      title: l10n.shareTitle,
      fields: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 260),
            child: Semantics(
              image: true,
              label: _position.board.inWords(l10n),
              child: AspectRatio(
                aspectRatio: picture.size.aspectRatio,
                child: CustomPaint(painter: picture),
              ),
            ),
          ),
        ),
        ChoiceBar<Side>(
          choices: [
            (value: Side.white, label: l10n.scanWhiteAtBottom, icon: null),
            (value: Side.black, label: l10n.scanBlackAtBottom, icon: null),
          ],
          selected: _bottom,
          onSelected: (side) => setState(() => _bottom = side),
        ),
        group([
          FilterChip(
            label: Text(l10n.shareTurn),
            selected: _hasTurn,
            onSelected: (isOn) => setState(() => _hasTurn = isOn),
          ),
          FilterChip(
            label: const Text('FEN'),
            selected: _hasFen,
            onSelected: (isOn) => setState(() => _hasFen = isOn),
          ),
        ]),
        group([
          // Computers have no good way to give a picture to another program, apart from the clipboard.
          if (isPhone)
            FilledButton.icon(
              onPressed: withPieces(
                () => _give(picture, (png) async {
                  await channel.share(png, name: pictureName);
                  return false;
                }),
              ),
              icon: const Icon(Icons.share_outlined),
              label: Text(l10n.sharePicture),
            ),
          button(
            Icons.copy,
            l10n.shareCopyPicture,
            withPieces(() => _give(picture, channel.copy, done: l10n.sharePictureCopied)),
          ),
          button(
            Icons.save_alt,
            l10n.shareSavePicture,
            withPieces(
              () => _give(
                picture,
                (png) => ref.read(saveFileProvider)(pictureName, png),
                done: l10n.sharePictureSaved,
              ),
            ),
          ),
        ]),
        const Divider(height: 1),
        group([
          button(
            Icons.copy,
            l10n.copyPosition,
            thenClose(() => copyText(context, _position.fen, l10n.positionCopied)),
          ),
          for (final (label, page) in [
            (l10n.shareOpenIn('Lichess'), onLichess(_position, _bottom)),
            (l10n.shareOpenIn('Chess.com'), onChessCom(_position, _bottom)),
            if (opening != null) (l10n.shareVideos(opening), videosAbout(opening)),
          ])
            button(Icons.open_in_new, label, thenClose(() => openOrCopy(context, ref, page))),
        ]),
      ],
      actions: [TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close))],
    );
  }
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/features/settings/board_gallery.dart';
import 'package:rooklab/features/settings/board_preview.dart';
import 'package:rooklab/features/settings/picture_choice.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// How boards look, with a board to see it on. The boards and pieces are on a page of their own.
class BoardSettings extends ConsumerWidget {
  const BoardSettings({super.key});

  static const _previewSize = 208.0;

  /// From here on the preview is beside the settings.
  static const _minWidthForTwo = 560.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);

    final preview = SizedBox(
      width: _previewSize,
      child: GestureDetector(
        excludeFromSemantics: true,
        onTap: () => context.go(BoardGallery.path),
        child: const BoardPreview(),
      ),
    );
    final settings = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (title, value, path) in [
          (l10n.boardDesign, ref.watch(boardDesignProvider).labelIn(l10n), BoardGallery.path),
          (l10n.pieces, ref.watch(pieceDesignProvider).label, BoardGallery.piecesPath),
        ])
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(title),
            subtitle: Text(value),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => context.go(path),
          ),
        const SizedBox(height: 12),
        SettingTitle(l10n.moveSpeed),
        ChoiceBar(
          choices: [
            for (final speed in MoveSpeed.values)
              (value: speed, label: speed.label(l10n), icon: null),
          ],
          selected: ref.watch(moveSpeedProvider),
          onSelected: (speed) => unawaited(ref.read(moveSpeedProvider.notifier).select(speed)),
        ),
      ],
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: LayoutBuilder(
            builder: (context, constraints) => constraints.maxWidth >= _minWidthForTwo
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      preview,
                      const SizedBox(width: 24),
                      Expanded(child: settings),
                    ],
                  )
                : Column(children: [preview, const SizedBox(height: 16), settings]),
          ),
        ),
        const BoardSwitches(),
      ],
    );
  }
}

extension on MoveSpeed {
  String label(AppLocalizations l10n) => switch (this) {
    MoveSpeed.instant => l10n.speedInstant,
    MoveSpeed.fast => l10n.speedFast,
    MoveSpeed.normal => l10n.speedNormal,
    MoveSpeed.slow => l10n.speedSlow,
  };
}

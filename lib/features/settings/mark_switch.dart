import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_sign.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_prompt.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_look.dart';
import 'package:rooklab/marks/mark_settings.dart';

/// Turns a kind of mark on or off.
class MarkSwitch extends ConsumerWidget {
  /// With its sign, its name and what it means.
  const MarkSwitch(this.kind, {super.key}) : isExplained = false;

  /// For a page that says all this already.
  const MarkSwitch.explained(this.kind, {super.key}) : isExplained = true;

  final MarkKind kind;
  final bool isExplained;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isOn = ref.watch(markSettingsProvider).kinds.contains(kind);
    final isMissing = kind == MarkKind.bestMove && !ref.watch(isReadyProvider(Download.stockfish));
    final subtitle = [
      if (!isExplained) '${kind.meaning(l10n)}.',
      if (isOn && isMissing) l10n.needsStockfish,
    ];
    return SwitchTile(
      secondary: isExplained ? null : MarkSign(kind),
      title: Text(isExplained ? l10n.markThis : kind.title(l10n)),
      subtitle: subtitle.isEmpty ? null : Text(subtitle.join(' ')),
      value: isOn,
      onChanged: (isOn) {
        unawaited(ref.read(markSettingsProvider.notifier).turn(kind, isOn: isOn));
        if (isOn && isMissing) unawaited(askForDownloads(context, ref, const {Download.stockfish}));
      },
    );
  }
}

/// The sign for a kind of mark, as large as an icon in a list.
class MarkSign extends StatelessWidget {
  const MarkSign(this.kind, {super.key});

  final MarkKind kind;

  @override
  Widget build(BuildContext context) =>
      SizedBox.square(dimension: 32, child: SignView(kind.sign(count: 8)));
}

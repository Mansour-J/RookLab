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

/// Turns a kind of mark on or off, and says what it means.
class MarkSwitch extends ConsumerWidget {
  const MarkSwitch(this.kind, {super.key});

  final MarkKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final isOn = ref.watch(markSettingsProvider).kinds.contains(kind);
    final needsEngine = kind == MarkKind.bestMove;
    final isMissing = needsEngine && !ref.watch(isReadyProvider(Download.stockfish));
    return SwitchTile(
      secondary: SizedBox.square(dimension: 32, child: SignView(kind.sign(count: 8))),
      title: Text(kind.title(l10n)),
      subtitle: Text([kind.meaning(l10n), if (isOn && isMissing) l10n.needsStockfish].join('. ')),
      value: isOn,
      onChanged: (isOn) {
        unawaited(ref.read(markSettingsProvider.notifier).turn(kind, isOn: isOn));
        if (isOn && isMissing) unawaited(askForDownloads(context, ref, const {Download.stockfish}));
      },
    );
  }
}

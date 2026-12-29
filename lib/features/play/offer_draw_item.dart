import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/features/play/bot_manners.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The part of a menu that offers the opponent a draw, or says why that is not possible now.
class OfferDrawItem extends ConsumerWidget {
  const OfferDrawItem({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(playProvider)!;
    final next = ref.read(playProvider.notifier).nextDrawOffer;
    final problem = switch (null) {
      _ when !ref.watch(isReadyProvider(Download.stockfish)) => l10n.drawNeedsStockfish,
      _ when next != null => l10n.offerDrawAgain(next),
      _ => null,
    };
    final canOffer = problem == null && state.isUsersTurn && state.draw != DrawTalk.asked;
    return AsButton(
      child: MenuItemButton(
        leadingIcon: const Icon(Icons.handshake_outlined),
        onPressed: canOffer ? onPressed : null,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(l10n.offerDraw),
            if (problem != null) Text(problem, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}

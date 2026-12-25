import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_game.dart';
import 'package:rooklab/features/play/play_setup.dart';
import 'package:rooklab/features/play/play_start.dart';

/// The game against the computer, or the choices for a new one. A game that is still there waits until
/// the user has started the new one.
class PlayScreen extends ConsumerWidget {
  const PlayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(playProvider.select((state) => state == null)) ||
          ref.watch(playStartProvider.select((start) => start != null))
      ? const PlaySetup()
      : const PlayGame();
}

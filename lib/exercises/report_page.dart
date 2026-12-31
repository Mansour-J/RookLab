import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialPageRoute;

/// The page with the report on a game of the library, opened after so many moves. The exercises do not know who makes
/// it. The app says.
final reportPageProvider = Provider<Widget Function(String id, {required int ply})>(
  (ref) => throw StateError('reportPageProvider has no value until the app overrides it.'),
);

/// Shows the game that an exercise is from. Going back leads to the exercise, as it was.
void showInGame(BuildContext context, WidgetRef ref, String id, {required int ply}) {
  // Not in the builder: the page is still there for a moment when the exercise below it, and its ref, are gone.
  final page = ref.read(reportPageProvider)(id, ply: ply);
  Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
}

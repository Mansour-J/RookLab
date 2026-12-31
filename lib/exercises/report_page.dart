import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show MaterialPageRoute;

/// The page with the report on a game of the library, opened after so many moves. The exercises do not know who makes
/// it. The app says.
final reportPageProvider = Provider<Widget Function(String id, {required int ply})>(
  (ref) => throw StateError('reportPageProvider has no value until the app overrides it.'),
);

/// Shows the game that an exercise is from. Going back leads to the exercise, as it was.
void showInGame(BuildContext context, WidgetRef ref, String id, {required int ply}) =>
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => ref.read(reportPageProvider)(id, ply: ply)),
    );

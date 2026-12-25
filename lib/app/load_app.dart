import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/app/app.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/storage/preferences.dart';

/// The app, with everything loaded that its first frame needs. Otherwise it would start in the wrong
/// colours and without pieces.
Future<Widget> loadApp() async {
  final preferences = await openPreferences();
  final container = ProviderContainer(
    overrides: [preferencesProvider.overrideWithValue(preferences)],
  );
  await container.read(pieceDesignProvider).load();
  return UncontrolledProviderScope(container: container, child: const RookLabApp());
}

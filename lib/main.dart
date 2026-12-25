import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/app/app.dart';
import 'package:rooklab/chessboard/board_style.dart';
import 'package:rooklab/storage/preferences.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final (preferences, _) = await (openPreferences(), BoardStyle.loadPieces()).wait;
  runApp(
    ProviderScope(
      overrides: [preferencesProvider.overrideWithValue(preferences)],
      child: const RookLabApp(),
    ),
  );
}

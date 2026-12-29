import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/engine/engine_connection.dart';
import 'package:rooklab/features/board/saved_board.dart';
import 'package:rooklab/features/play/play_state.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/storage/saved_text.dart';

/// Saves what is not saved yet when the app is left. It may not come back from the background.
///
/// This cannot be the only time to save. Flutter does not notice that a window closes on Windows if
/// another program has added a window to ours, as some tools for arranging windows do.
class SaveOnExit extends ConsumerStatefulWidget {
  const SaveOnExit({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<SaveOnExit> createState() => _SaveOnExitState();
}

class _SaveOnExitState extends ConsumerState<SaveOnExit> {
  late final List<SavedText> _texts;
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _texts = [
      ref.read(savedBoardProvider),
      ref.read(savedPlayProvider),
      ref.read(savedStatisticsProvider),
    ];
    _listener = AppLifecycleListener(
      onHide: () => unawaited(_flush()),
      // The window waits for the answer before it closes.
      onExitRequested: () async {
        await _flush();
        endPrograms();
        return AppExitResponse.exit;
      },
    );
  }

  Future<void> _flush() => [for (final text in _texts) text.flush()].wait;

  @override
  void dispose() {
    _listener.dispose();
    unawaited(_flush());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

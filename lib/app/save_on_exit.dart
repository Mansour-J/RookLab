import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/features/board/saved_board.dart';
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
  late final SavedText _board;
  late final AppLifecycleListener _listener;

  @override
  void initState() {
    super.initState();
    _board = ref.read(savedBoardProvider);
    _listener = AppLifecycleListener(
      onHide: () => unawaited(_board.flush()),
      // The window waits for the answer before it closes.
      onExitRequested: () async {
        await _board.flush();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    unawaited(_board.flush());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

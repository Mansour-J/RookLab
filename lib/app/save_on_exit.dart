import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/features/board/saved_board.dart';
import 'package:rooklab/storage/saved_text.dart';

/// Saves what is not saved yet when the app is left. It may not come back from the background.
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
      // When a window is closed. The app waits for the answer.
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

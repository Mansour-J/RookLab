import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rooklab/app/app_destination.dart';
import 'package:rooklab/app/app_shell.dart';
import 'package:rooklab/app/branch_switcher.dart';
import 'package:rooklab/app/engine_notice.dart';
import 'package:rooklab/app/picture_receiver.dart';
import 'package:rooklab/app/update_prompt.dart';
import 'package:rooklab/app/usage_watcher.dart';
import 'package:rooklab/downloads/download_prompt.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/board/board_screen.dart';
import 'package:rooklab/features/board/editor_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppDestination.values.first.path,
    // For an address that does not exist, say from an outdated link.
    onException: (context, state, router) => router.go(AppDestination.values.first.path),
    routes: [
      StatefulShellRoute(
        builder: (context, state, shell) => UsageWatcher(
          location: state.uri.path,
          page: state.fullPath ?? '',
          child: UpdatePrompt(
            child: DownloadPrompt(
              child: EngineNotice(
                location: state.uri.path,
                child: PictureReceiver(
                  child: AppShell(location: state.uri.path, shell: shell),
                ),
              ),
            ),
          ),
        ),
        navigatorContainerBuilder: (context, shell, branches) =>
            BranchSwitcher(currentIndex: shell.currentIndex, branches: branches),
        branches: [
          for (final destination in AppDestination.values)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: destination.path,
                  builder: (context, state) => destination.screen,
                  routes: destination.pages,
                ),
              ],
            ),
          // Not in the navigation. It has a branch of its own, so that the page that opened it stays as it
          // was, and so does the board.
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: boardLocation,
                builder: (context, _) => BoardScreen(onBack: () => AppShell.leaveBoard(context)),
                routes: [
                  GoRoute(path: 'editor', builder: (_, _) => const EditorScreen()),
                  AppDestination.marks,
                ],
              ),
            ],
          ),
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

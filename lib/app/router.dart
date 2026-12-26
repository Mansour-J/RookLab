import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:rooklab/app/app_destination.dart';
import 'package:rooklab/app/app_shell.dart';
import 'package:rooklab/app/branch_switcher.dart';
import 'package:rooklab/downloads/download_prompt.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final router = GoRouter(
    initialLocation: AppDestination.board.path,
    // An address that does not exist, say from an outdated link, leads to the board.
    onException: (context, state, router) => router.go(AppDestination.board.path),
    routes: [
      StatefulShellRoute(
        builder: (context, state, shell) => DownloadPrompt(child: AppShell(shell: shell)),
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
        ],
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

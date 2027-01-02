import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app_destination.dart';
import 'package:rooklab/chessboard/board_layout.dart';
import 'package:rooklab/design/brand_mark.dart';
import 'package:rooklab/design/double_tap.dart';
import 'package:rooklab/design/in_front.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/exercises/exercise_room.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/page_shortcuts.dart';

/// The main navigation around the current screen: a bar at the bottom on phones, a rail at the side
/// where there is room for it.
///
/// An exercise does without the bar. Its button takes that place, and its page has a way out of its own.
///
/// The board belongs to the destination that opened it: that one stays selected, and going back leads
/// there, to the page as it was.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.location, required this.shell});

  /// The address of the page that is open.
  final String location;

  final StatefulNavigationShell shell;

  /// Whether the page at an address has a board that wants to be large, and a way back of its own. A game against the
  /// computer has none.
  static bool hasBoardAndWayBack(String location) => switch (Uri.parse(location).pathSegments) {
    ['board', ...] => true,
    ['games' || 'training', ..., 'game', _] => true,
    ['games' || 'training', ..., 'insights', _, _] => true,
    ['training', 'games', 'finding', _, _] => true,
    ['training', 'puzzles' || 'streak' || 'storm' || 'today' || 'openings', ...] => true,
    ['training', 'scan'] => true,
    ['training', 'games', 'mistakes'] => true,
    ['training', 'games', 'own', ..., 'puzzle'] => true,
    ['training', 'repertoire' || 'traps', _, ...] => true,
    ['training', 'progress', 'puzzles'] => true,
    ['training', 'woodpecker' || 'spaced', _, 'train' || 'more'] => true,
    ['training', 'studies', 'train'] => true,
    ['books', _, _] => true,
    _ => false,
  };

  /// Whether the page at an address is for exercises. It stays without the bar from before the first of them is there
  /// until the user has seen how it went, so that nothing moves in between.
  static bool isForExercises(String location) => switch (Uri.parse(location).pathSegments) {
    ['training', 'puzzles' || 'streak' || 'storm' || 'today', ...] => true,
    ['training', 'games', 'mistakes'] => true,
    ['training', 'games', 'own', ..., 'puzzle'] => true,
    ['training', 'openings', 'repeat'] => true,
    ['training', 'repertoire', _, 'train' || 'lines'] => true,
    ['training', 'traps', _] => true,
    ['training', 'progress', 'puzzles'] => true,
    ['training', 'woodpecker' || 'spaced', _, 'train' || 'more'] => true,
    ['training', 'studies', 'train'] => true,
    _ => false,
  };

  /// Goes from the board back to where the user came from. The [context] is that of a page.
  static void leaveBoard(BuildContext context) =>
      context.findAncestorStateOfType<_AppShellState>()!._leaveBoard();

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// The destination that is open, or that the board was opened from.
  int _destination = 0;

  /// The exercises that are in front of the user. Those on the page of a report, for example, have no address.
  final _exercises = <Object>{};

  /// Whether there was one when the shell was built.
  bool _hasExercise = false;

  /// The last button of an exercise is where the bar comes back, or a button of the page that says how it went. A double
  /// tap on it should not lead anywhere else.
  final _guard = DoubleTapGuard();

  bool get _isForExercises => _hasExercise || AppShell.isForExercises(widget.location);

  StatefulNavigationShell get _shell => widget.shell;

  bool get _isBoard => _shell.currentIndex >= AppDestination.values.length;

  @override
  void initState() {
    super.initState();
    _follow();
  }

  @override
  void didUpdateWidget(AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    _follow();
    if (AppShell.isForExercises(oldWidget.location) && !_isForExercises) _guard.begin();
  }

  @override
  void dispose() {
    _guard.dispose();
    super.dispose();
  }

  void _onExercise(Object exercise, {required bool isOpen}) {
    isOpen ? _exercises.add(exercise) : _exercises.remove(exercise);
    if (_exercises.isNotEmpty == _hasExercise) return;
    // One makes place for the next while widgets are built.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _exercises.isNotEmpty == _hasExercise) return;
      setState(() => _hasExercise = _exercises.isNotEmpty);
      if (!_hasExercise) _guard.begin();
    });
  }

  void _follow() {
    if (!_isBoard) _destination = _shell.currentIndex;
  }

  void _leaveBoard() => _shell.goBranch(_destination);

  /// Selecting the current destination again leads back to its first page.
  void _open(BuildContext context, int index) {
    SelectionFeedback.give(context);
    _shell.goBranch(index, initialLocation: index == _shell.currentIndex);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final size = WindowSize.of(context);
    final Size(:height) = MediaQuery.sizeOf(context);
    final hasRail =
        !((_hasExercise || AppShell.hasBoardAndWayBack(widget.location)) &&
            _isBoardNarrow(context));
    final screen = InFront(
      isInFront: ModalRoute.isCurrentOf(context) ?? true,
      child: ExerciseRoom(onChanged: _onExercise, child: _shell),
    );

    // Going back leaves the app from the first destination only. From the others it leads there, and from
    // the board to where it was opened.
    return PopScope(
      canPop: _shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _isBoard ? _leaveBoard() : _shell.goBranch(0);
      },
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        // A page with keys of its own has answered before this.
        onKeyEvent: (_, event) {
          if (!PageKeys.asksForKeys(event)) return KeyEventResult.ignored;
          unawaited(showPageKeys(context, const []));
          return KeyEventResult.handled;
        },
        child: AnnotatedRegion<SystemUiOverlayStyle>(
          value: _systemBarsFor(Theme.of(context).brightness),
          child: DoubleTapShield(
            _guard,
            child: size == WindowSize.compact
                ? Scaffold(
                    body: screen,
                    // By the size of the window and not by the room that is left, so that nothing changes when a
                    // keyboard opens. Without the names, a long press shows them, and screen readers say them.
                    bottomNavigationBar: _isForExercises
                        ? null
                        : NavigationBar(
                            height: height >= _minHeightForNames ? 64 : 56,
                            labelBehavior: height >= _minHeightForNames
                                ? NavigationDestinationLabelBehavior.alwaysShow
                                : NavigationDestinationLabelBehavior.alwaysHide,
                            selectedIndex: _destination,
                            onDestinationSelected: (index) => _open(context, index),
                            destinations: [
                              for (final destination in AppDestination.values)
                                NavigationDestination(
                                  icon: Icon(destination.icon),
                                  selectedIcon: Icon(destination.selectedIcon),
                                  label: destination.label(l10n),
                                ),
                            ],
                          ),
                  )
                : Scaffold(
                    body: Row(
                      children: [
                        if (hasRail)
                          _Rail(
                            selectedIndex: _destination,
                            onSelected: (index) => _open(context, index),
                          ),
                        // The page stays the same one, with and without the rail.
                        Expanded(
                          key: const ValueKey('page'),
                          child: _BesideRail(hasRail: hasRail, child: screen),
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }

  /// Where a phone has room for the names of the destinations. On lower ones, the board needs it more.
  static const _minHeightForNames = 700;

  /// Whether a board would be larger without the rail, because the width limits it and not the height.
  static bool _isBoardNarrow(BuildContext context) {
    final Size(:width, :height) = MediaQuery.sizeOf(context);
    return width - _Rail.width - BoardLayout.minWidthBeside < height;
  }

  /// Screens without an app bar would otherwise leave the icons of the system in the wrong colour.
  static SystemUiOverlayStyle _systemBarsFor(Brightness brightness) {
    final icons = switch (brightness) {
      Brightness.light => Brightness.dark,
      Brightness.dark => Brightness.light,
    };
    return SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarBrightness: brightness,
      statusBarIconBrightness: icons,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarIconBrightness: icons,
    );
  }
}

/// Tells [child] that the rail already keeps clear of a camera cutout on its side.
///
/// This is a widget because it needs a context inside the [Scaffold]. The one outside does not know
/// that there is room for the keyboard already, and would make [child] leave that room a second time.
class _BesideRail extends StatelessWidget {
  const _BesideRail({required this.hasRail, required this.child});

  final bool hasRail;
  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.removePadding(
    context: context,
    removeLeft: hasRail && Directionality.of(context) == TextDirection.ltr,
    removeRight: hasRail && Directionality.of(context) == TextDirection.rtl,
    child: child,
  );
}

class _Rail extends StatelessWidget {
  const _Rail({required this.selectedIndex, required this.onSelected});

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const width = 80.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return NavigationRail(
      minWidth: width,
      leading: WindowSize.of(context) == WindowSize.large
          ? const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: BrandMark(size: 32))
          : null,
      labelType: NavigationRailLabelType.all,
      // On a phone held sideways the destinations can be taller than the screen.
      scrollable: true,
      selectedIndex: selectedIndex,
      onDestinationSelected: onSelected,
      destinations: [
        for (final destination in AppDestination.values)
          NavigationRailDestination(
            icon: Icon(destination.icon),
            selectedIcon: Icon(destination.selectedIcon),
            label: Text(destination.label(l10n)),
          ),
      ],
    );
  }
}

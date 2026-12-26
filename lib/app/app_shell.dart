import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/app_destination.dart';
import 'package:rooklab/design/brand_mark.dart';
import 'package:rooklab/design/in_front.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// The main navigation around the current screen: a bar at the bottom on phones, a rail at the side
/// where there is room for it.
///
/// The board belongs to the destination that opened it: that one stays selected, and going back leads
/// there, to the page as it was.
class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.shell});

  final StatefulNavigationShell shell;

  /// Goes from the board back to where the user came from. The [context] is that of a page.
  static void leaveBoard(BuildContext context) =>
      context.findAncestorStateOfType<_AppShellState>()!._leaveBoard();

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  /// The destination that is open, or that the board was opened from.
  int _destination = 0;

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
    final screen = InFront(isInFront: ModalRoute.isCurrentOf(context) ?? true, child: _shell);

    // Going back leaves the app from the first destination only. From the others it leads there, and from
    // the board to where it was opened.
    return PopScope(
      canPop: _shell.currentIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _isBoard ? _leaveBoard() : _shell.goBranch(0);
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: _systemBarsFor(Theme.of(context).brightness),
        child: size == WindowSize.compact
            ? Scaffold(
                body: screen,
                bottomNavigationBar: NavigationBar(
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
                    _Rail(
                      isExtended: size == WindowSize.large,
                      selectedIndex: _destination,
                      onSelected: (index) => _open(context, index),
                    ),
                    Expanded(child: _BesideRail(child: screen)),
                  ],
                ),
              ),
      ),
    );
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

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) => SizedBox(
    width: _Rail.extendedWidth,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 16, 16),
      child: Row(
        children: [
          const BrandMark(size: 32),
          const SizedBox(width: 12),
          // Part of the logo, so it stays the same size when the user enlarges text.
          Text(
            'RookLab',
            style: Theme.of(context).textTheme.titleLarge,
            textScaler: TextScaler.noScaling,
          ),
        ],
      ),
    ),
  );
}

/// Tells [child] that the rail already keeps clear of a camera cutout on its side.
///
/// This is a widget because it needs a context inside the [Scaffold]. The one outside does not know
/// that there is room for the keyboard already, and would make [child] leave that room a second time.
class _BesideRail extends StatelessWidget {
  const _BesideRail({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => MediaQuery.removePadding(
    context: context,
    removeLeft: Directionality.of(context) == TextDirection.ltr,
    removeRight: Directionality.of(context) == TextDirection.rtl,
    child: child,
  );
}

class _Rail extends StatelessWidget {
  const _Rail({required this.isExtended, required this.selectedIndex, required this.onSelected});

  final bool isExtended;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const extendedWidth = 208.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return NavigationRail(
      extended: isExtended,
      minExtendedWidth: extendedWidth,
      leading: isExtended ? const _Brand() : null,
      labelType: isExtended ? NavigationRailLabelType.none : NavigationRailLabelType.all,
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

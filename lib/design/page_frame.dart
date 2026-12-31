import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// How wide the middle of a page gets.
enum PageWidth {
  /// Where something is chosen or set.
  choices(560),

  /// Longer lines are hard to read.
  text(720),

  /// For everything that is in columns.
  full(1200);

  const PageWidth(this.pixels);

  final double pixels;
}

/// A page with a title. The title, the buttons at the top, and what is at the bottom are as wide as the [body], in
/// the middle of the room that there is.
class PageFrame extends StatelessWidget {
  const PageFrame({
    super.key,
    this.width = PageWidth.full,
    this.leading,
    required this.title,
    this.actions = const [],
    this.top,
    required this.body,
    this.bottom,
  });

  final PageWidth width;
  final Widget? leading;
  final Widget title;
  final List<Widget> actions;

  /// Below the title, and as wide as the body.
  final PreferredSizeWidget? top;

  final Widget body;

  /// Stays in sight below the [body].
  final Widget? bottom;

  /// What Material 3 leaves beside the buttons and the title.
  static const _edge = 4.0;
  static const _button = 48.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final margin = math.max(0, constraints.maxWidth - width.pixels) / 2;
      Widget inMiddle(Widget child) => Padding(
        padding: EdgeInsets.symmetric(horizontal: margin),
        child: child,
      );
      return Scaffold(
        appBar: AppBar(
          automaticallyImplyLeading: false,
          leadingWidth: leading == null ? 0 : margin + _edge + _button + _edge,
          leading: leading == null
              ? null
              : Padding(
                  padding: EdgeInsets.only(left: margin + _edge, right: _edge),
                  child: Center(child: leading),
                ),
          titleSpacing: leading == null ? margin + 16 : 8,
          title: _FittingTitle(title),
          actions: actions,
          actionsPadding: EdgeInsets.only(right: margin + _edge),
          bottom: switch (top) {
            null => null,
            final top => PreferredSize(preferredSize: top.preferredSize, child: inMiddle(top)),
          },
        ),
        body: inMiddle(body),
        bottomNavigationBar: bottom == null ? null : inMiddle(bottom!),
      );
    },
  );
}

/// A title that does not fit gets smaller, and one that still does not fit gets a second line. So nobody has to guess
/// the end of it, on a small phone or with large text.
class _FittingTitle extends StatelessWidget {
  const _FittingTitle(this.title);

  final Widget title;

  /// Down to the size of the headings below it. Two lines of that are as high as the bar allows.
  static const _smallest = 16 / 22;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: AlignmentDirectional.centerStart,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: constraints.maxWidth / _smallest),
        child: DefaultTextStyle.merge(softWrap: true, maxLines: 2, child: title),
      ),
    ),
  );
}

/// How many columns of at least [minWidth] fit into [width]. With larger text there are fewer.
int columnsIn(BuildContext context, double width, {required double minWidth, int max = 2}) {
  final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
  return (width / (minWidth * scale)).floor().clamp(1, max);
}

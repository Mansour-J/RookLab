import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/as_button.dart';

/// A line that shows more below it when it is tapped.
class FoldingLine extends StatefulWidget {
  const FoldingLine({
    super.key,
    required this.label,
    this.value,
    required this.isOpen,
    required this.onTap,
    required this.child,
  });

  /// What it is about.
  final Widget label;

  /// The most important part of what is below.
  final String? value;

  final bool isOpen;
  final VoidCallback onTap;

  /// What is below it while it is open.
  final Widget child;

  @override
  State<FoldingLine> createState() => _FoldingLineState();
}

class _FoldingLineState extends State<FoldingLine> {
  @override
  void didUpdateWidget(FoldingLine oldWidget) {
    super.didUpdateWidget(oldWidget);
    // It opens below the edge, or has moved away because another one above it was closed.
    if (widget.isOpen && !oldWidget.isOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _bringIntoSight());
    }
  }

  void _bringIntoSight() {
    if (!mounted) return;
    // The line itself is what matters if there is no room for all of it.
    for (final policy in const [
      ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
      ScrollPositionAlignmentPolicy.keepVisibleAtStart,
    ]) {
      unawaited(Scrollable.ensureVisible(context, alignmentPolicy: policy));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final FoldingLine(:label, :value, :isOpen, :onTap, :child) = widget;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AsButton(
          child: Semantics(
            expanded: isOpen,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                child: Row(
                  children: [
                    Expanded(
                      // A value that does not fit beside its name goes below it.
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 12,
                        children: [
                          DefaultTextStyle.merge(
                            // Most of them fit next to their value then, also on a phone.
                            style: theme.textTheme.bodyLarge?.copyWith(letterSpacing: 0.1),
                            child: label,
                          ),
                          if (value != null) Text(value, style: theme.textTheme.titleMedium),
                        ],
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      isOpen ? Icons.expand_less : Icons.expand_more,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (isOpen) Padding(padding: const EdgeInsets.fromLTRB(16, 2, 16, 16), child: child),
      ],
    );
  }
}

/// One of the [FoldingLines], and what is below it while it is open.
typedef Fold = ({String label, String? value, WidgetBuilder builder});

/// Lines on a card of which one is open at a time.
class FoldingLines extends StatefulWidget {
  const FoldingLines(this.lines, {super.key});

  /// Each has another label.
  final List<Fold> lines;

  @override
  State<FoldingLines> createState() => _FoldingLinesState();
}

class _FoldingLinesState extends State<FoldingLines> {
  /// The label of the one that is open.
  String? _open;

  @override
  Widget build(BuildContext context) => Card(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (index, (:label, :value, :builder)) in widget.lines.indexed) ...[
          if (index > 0) const Divider(indent: 16, endIndent: 16),
          FoldingLine(
            key: ValueKey(label),
            label: Text(label),
            value: value,
            isOpen: _open == label,
            onTap: () => setState(() => _open = _open == label ? null : label),
            child: Builder(builder: builder),
          ),
        ],
      ],
    ),
  );
}

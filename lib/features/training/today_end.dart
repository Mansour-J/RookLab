import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/accents.dart';
import 'package:rooklab/design/chess_colors.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/woodpecker_icon.dart';
import 'package:rooklab/features/training/woodpecker_words.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/training/due.dart';
import 'package:rooklab/training/woodpecker.dart';

/// How a training went, and what else there is. Whatever that is, the way out stays in sight.
class TodayEnd extends StatelessWidget {
  const TodayEnd({
    super.key,
    required this.title,
    required this.text,
    this.goOn,
    this.waiting = (fresh: null, cycle: null),
    required this.onLearn,
    required this.onClose,
  });

  final String title;

  /// Empty if there is nothing to say.
  final String text;

  /// If there is more of the same.
  final ({String label, VoidCallback onPressed})? goOn;

  /// What the user can begin or go on with.
  final Waiting waiting;

  /// Begins the new puzzles.
  final VoidCallback onLearn;

  final VoidCallback onClose;

  /// Room for one of the two columns.
  static const _minWidth = 380.0;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final offers = [
      if (waiting.fresh case (:final set, :final puzzles))
        _Offer(
          icon: const AccentIcon(Icons.event_repeat, accent: Accent.green),
          title: l10n.newPuzzles(puzzles.length),
          text: l10n.newPuzzlesOf(set.name),
          label: l10n.learnNew(puzzles.length),
          isFirst: true,
          onPressed: onLearn,
        ),
      if (waiting.cycle case final set?) _CycleOffer(set, isFirst: waiting.fresh == null),
    ];
    final message = Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      child: Column(
        children: [
          Icon(Icons.check_circle_outline, size: 56, color: theme.colorScheme.goodMove),
          const SizedBox(height: 12),
          Semantics(
            header: true,
            liveRegion: true,
            child: Text(title, textAlign: TextAlign.center, style: theme.textTheme.headlineSmall),
          ),
          if (text.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              text,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyLarge?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
    final buttons = Padding(
      padding: const EdgeInsets.all(8),
      child: goOn == null && offers.isEmpty
          ? FilledButton(onPressed: onClose, child: Text(l10n.finish))
          : Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                if (goOn case (:final label, :final onPressed))
                  FilledButton(onPressed: onPressed, child: Text(label)),
                TextButton(onPressed: onClose, child: Text(l10n.enoughForToday)),
              ],
            ),
    );
    if (offers.isEmpty) return Center(child: _Pinned(message, below: buttons));

    final more = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Semantics(
            header: true,
            child: Text(l10n.moreIfYouWant, style: theme.textTheme.titleMedium),
          ),
          ...offers,
        ],
      ),
    );
    return LayoutBuilder(
      // Where there is height enough, below each other is easier to read.
      builder: (context, constraints) =>
          constraints.maxWidth > constraints.maxHeight &&
              columnsIn(context, constraints.maxWidth, minWidth: _minWidth) > 1
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _Pinned(message, below: buttons)),
                Expanded(child: SingleChildScrollView(child: more)),
              ],
            )
          : Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: PageWidth.choices.pixels),
                child: _Pinned(Column(children: [message, more]), below: buttons),
              ),
            ),
    );
  }
}

/// Something with [below] right after it. Where there is not enough room, only the [child] scrolls.
class _Pinned extends StatelessWidget {
  const _Pinned(this.child, {required this.below});

  final Widget child;
  final Widget below;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(child: SingleChildScrollView(child: child)),
      below,
    ],
  );
}

/// Something that the user can go on with.
class _Offer extends StatelessWidget {
  const _Offer({
    required this.icon,
    required this.title,
    required this.text,
    required this.label,
    required this.isFirst,
    required this.onPressed,
  });

  final Widget icon;
  final String title;
  final String text;

  /// What the button says.
  final String label;

  /// Whether nothing else should come before it.
  final bool isFirst;

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MergeSemantics(
              child: Row(
                children: [
                  icon,
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: theme.textTheme.titleMedium),
                        const SizedBox(height: 2),
                        Text(
                          text,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (isFirst)
              FilledButton(onPressed: onPressed, child: Text(label))
            else
              FilledButton.tonal(onPressed: onPressed, child: Text(label)),
          ],
        ),
      ),
    );
  }
}

/// The cycle that the user is in. How long the rest took is read only here, because a set can have thousands of results.
class _CycleOffer extends ConsumerWidget {
  const _CycleOffer(this.set, {required this.isFirst});

  final WoodpeckerSet set;
  final bool isFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final open = set.open!;
    return _Offer(
      icon: const AccentIcon.drawn(WoodpeckerIcon(), accent: Accent.brick),
      title: l10n.setAndCycle(set.name, open.number),
      text: [
        '${l10n.puzzlesDoneOf(open.done, set.size)}.',
        ?set.timeOfRest(l10n, ref.watch(setHistoryProvider(set.id))),
      ].join(' '),
      label: l10n.goOnWithCycle,
      isFirst: isFirst,
      onPressed: () => context.go('${setLocation(set.id)}/train'),
    );
  }
}

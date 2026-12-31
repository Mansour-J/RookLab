import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A page that belongs to the Training screen, with a way back.
class TrainingPage extends StatelessWidget {
  const TrainingPage({
    super.key,
    required this.title,
    this.width = PageWidth.text,
    this.actions = const [],
    this.onBack,
    this.backLabel,
    this.bottom,
    required this.child,
  });

  final String title;
  final PageWidth width;
  final List<Widget> actions;

  /// For a page that has something to do before it is left, or that was reached from another one.
  final VoidCallback? onBack;

  /// Where that leads, if not to the Training screen.
  final String? backLabel;

  /// Stays in sight below the [child].
  final Widget? bottom;

  final Widget child;

  @override
  Widget build(BuildContext context) => PageFrame(
    width: width,
    leading: IconButton(
      onPressed: onBack ?? () => context.go('/training'),
      tooltip: backLabel ?? AppLocalizations.of(context).backToTraining,
      icon: const Icon(Icons.arrow_back),
    ),
    title: Text(title),
    actions: actions,
    body: child,
    bottom: bottom,
  );
}

/// Says why there is nothing to do.
class TrainingMessage extends StatelessWidget {
  const TrainingMessage(
    this.text, {
    super.key,
    this.icon = Icons.check_circle_outline,
    this.action,
  });

  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Column(
          children: [
            Icon(icon, size: 48, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(text, textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodyLarge),
            if (action case final action?) ...[const SizedBox(height: 24), action],
          ],
        ),
      ),
    ),
  );
}

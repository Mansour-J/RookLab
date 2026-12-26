import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// A page that is reached from the Training screen, with a way back.
class TrainingPage extends StatelessWidget {
  const TrainingPage({super.key, required this.title, this.onBack, required this.child});

  final String title;

  /// For a page that has something to do before it is left.
  final VoidCallback? onBack;

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: IconButton(
        onPressed: onBack ?? () => context.go('/training'),
        tooltip: AppLocalizations.of(context).backToTraining,
        icon: const Icon(Icons.arrow_back),
      ),
      title: Text(title),
    ),
    body: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: child),
    ),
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

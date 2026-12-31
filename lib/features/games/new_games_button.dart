import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Asks the sites for new games, and shows that it does.
class NewGamesButton extends StatelessWidget {
  const NewGamesButton({super.key, required this.isLoading, required this.onPressed});

  final bool isLoading;

  /// Null if it is in the menu instead.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    const progress = SizedBox.square(
      dimension: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
    if (onPressed == null) return isLoading ? progress : const SizedBox();
    return TextButton.icon(
      onPressed: isLoading ? null : onPressed,
      icon: isLoading ? progress : const Icon(Icons.refresh),
      label: Text(AppLocalizations.of(context).newGames),
    );
  }
}

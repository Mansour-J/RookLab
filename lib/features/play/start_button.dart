import 'package:material_ui/material_ui.dart';

/// Stays in sight below the choices, which may be scrolled away. So it says itself what it starts.
class StartButton extends StatelessWidget {
  const StartButton(this.label, {super.key, required this.onPressed});

  final String label;

  /// Null if there can be no such game.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: SizedBox(
      width: double.infinity,
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: const Icon(Icons.play_arrow),
        // Two names can take two lines, and large text even more.
        label: Text(label, textAlign: TextAlign.center),
      ),
    ),
  );
}

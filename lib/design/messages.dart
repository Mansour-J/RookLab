import 'package:material_ui/material_ui.dart';

/// Keeps the messages at the bottom narrow in a wide window. There they would otherwise be in front of the
/// buttons beside the board.
class MessageWidth extends StatelessWidget {
  const MessageWidth({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final messages = theme.snackBarTheme;
    return Theme(
      data: theme.copyWith(
        snackBarTheme: MediaQuery.widthOf(context) < 840 ? messages : messages.copyWith(width: 360),
      ),
      child: child,
    );
  }
}

/// Shows a [message] for a moment.
void showMessage(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Shows a [message] about something that the user can still take back.
void showWithUndo(
  BuildContext context,
  String message, {
  required String label,
  required VoidCallback onUndo,
}) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(message),
      action: SnackBarAction(label: label, onPressed: onUndo),
      persist: false,
    ),
  );

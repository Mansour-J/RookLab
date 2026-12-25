import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Copies [text], and shows a [confirmation] or that it did not work.
Future<void> copyText(BuildContext context, String text, String confirmation) async {
  final failure = AppLocalizations.of(context).copyFailed;
  final messenger = ScaffoldMessenger.of(context);
  var message = confirmation;
  try {
    await Clipboard.setData(ClipboardData(text: text));
  } on PlatformException {
    // On Windows, only one program at a time can use the clipboard.
    message = failure;
  }
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

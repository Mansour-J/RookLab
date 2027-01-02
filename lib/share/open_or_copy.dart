import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/updates/open_page.dart';

/// Opens a page in the browser. If that does not work, the user gets its address to paste.
Future<void> openOrCopy(BuildContext context, WidgetRef ref, Uri page) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  if (await ref.read(openPageProvider)(page)) return;
  await Clipboard.setData(ClipboardData(text: '$page'));
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(l10n.addressCopied)));
}

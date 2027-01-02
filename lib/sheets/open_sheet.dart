import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/sheets/sheet.dart';

/// Opens the page on which the user sees how a sheet with these exercises looks, changes that, and saves it. The [title]
/// is the text at the top to begin with, such as the name of a folder. Overridden in `app/connections.dart`.
typedef OpenSheet = void Function(List<SheetEntry> entries, {String? title});

final openSheetProvider = Provider<OpenSheet>(
  (ref) => throw StateError('openSheetProvider has no value until the app overrides it.'),
);

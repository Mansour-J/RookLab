import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows the report on a game of the library, opened after so many moves. Most features do not know who
/// does that. The app says.
final openReportProvider = Provider<void Function(String id, {required int ply})>(
  (ref) => throw StateError('openReportProvider has no value until the app overrides it.'),
);

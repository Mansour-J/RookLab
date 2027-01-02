import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Opens the page of the study with this identifier. Overridden in `app/connections.dart`.
final openStudyProvider = Provider<void Function(String id)>(
  (ref) => throw StateError('openStudyProvider has no value until the app overrides it.'),
);

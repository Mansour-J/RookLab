import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shows the study with this identifier on the board, where everything that is changed belongs to it. Overridden in
/// `app/connections.dart`.
final openStudyProvider = Provider<void Function(String id)>(
  (ref) => throw StateError('openStudyProvider has no value until the app overrides it.'),
);

/// Opens the page with the name of the study and what is learned with it.
final openStudyPageProvider = Provider<void Function(String id)>(
  (ref) => throw StateError('openStudyPageProvider has no value until the app overrides it.'),
);

/// Trains the study.
final trainStudyProvider = Provider<void Function(String id)>(
  (ref) => throw StateError('trainStudyProvider has no value until the app overrides it.'),
);

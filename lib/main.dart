import 'package:flutter/widgets.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/app/failed_start.dart';
import 'package:rooklab/app/load_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final errors = ErrorLog()..listen();
  final Widget app;
  try {
    app = await loadApp(errors: errors);
  } on Object {
    await tellOfFailedStart(errors);
    // Nobody catches it, so now it gets there.
    rethrow;
  }
  runApp(app);
}

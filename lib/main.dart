import 'package:flutter/widgets.dart';
import 'package:rooklab/app/load_app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await loadApp());
}

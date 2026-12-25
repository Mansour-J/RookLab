import 'dart:convert';

import 'package:flutter/services.dart';

/// Reads a file from `assets/training`.
///
/// `loadString` would start an isolate for files of this size, which takes longer than reading them.
Future<String> readTrainingAsset(String name) async {
  final data = await rootBundle.load('assets/training/$name');
  return utf8.decode(Uint8List.sublistView(data));
}

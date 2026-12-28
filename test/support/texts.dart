import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _texts = jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync()) as Map<String, Object?>;

/// Checks that each of the [values] has the text that is called after it, such as `trapLegal` for
/// `Trap.legal`, and that no two say the same.
void expectOwnTexts<T extends Enum>(
  String prefix,
  List<T> values,
  String Function(T value) textOf,
) {
  final found = {for (final value in values) value: textOf(value)};
  expect(found, {
    for (final value in values)
      value: _texts['$prefix${value.name[0].toUpperCase()}${value.name.substring(1)}'],
  });
  expect(found.values.toSet(), hasLength(values.length), reason: prefix);
}

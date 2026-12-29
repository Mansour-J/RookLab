import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/notation/limit_words.dart';

void main() {
  test('a limit is written so that everybody understands it', () {
    final l10n = AppLocalizationsEn();
    for (final (limit, words) in const [
      (EngineLimit(depth: 20), 'Depth 20'),
      (EngineLimit(nodes: 5000000), '5,000,000 nodes'),
      (EngineLimit(time: Duration(milliseconds: 200)), '0.2 seconds for each position'),
      (EngineLimit(time: Duration(seconds: 1)), '1 second for each position'),
      (EngineLimit(time: Duration(seconds: 60)), '60 seconds for each position'),
      (
        EngineLimit(depth: 20, time: Duration(seconds: 5)),
        'Depth 20, at most 5 seconds for each position',
      ),
      (
        EngineLimit(nodes: 100000, time: Duration(seconds: 1)),
        '100,000 nodes, at most 1 second for each position',
      ),
    ]) {
      expect(limit.inWords(l10n), words);
    }
  });
}

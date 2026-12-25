import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/chess/game_speed.dart';

void main() {
  for (final (text, speed) in [
    ('60', GameSpeed.bullet),
    ('120+1', GameSpeed.bullet),
    ('180', GameSpeed.blitz),
    ('300+3', GameSpeed.blitz),
    ('600', GameSpeed.rapid),
    ('900+10', GameSpeed.rapid),
    ('1800', GameSpeed.classical),
    ('1/86400', GameSpeed.correspondence),
    ('-', null),
    ('40/7200:3600', null),
    (null, null),
  ]) {
    test('$text is ${speed?.name}', () => expect(GameSpeed.of(text), speed));
  }
}

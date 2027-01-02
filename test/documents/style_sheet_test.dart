import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/documents/epub/style_sheet.dart';

void main() {
  TextLook look(String style, {TextLook parent = plainLook}) =>
      StyleSheet().lookOf('p', const [], style, parent: parent);

  test('reads how text looks', () {
    expect(look('font-weight: 700').isBold, isTrue);
    expect(look('font-weight: bold !important').isBold, isTrue);
    expect(look('FONT-WEIGHT: 400').isBold, isFalse);
    expect(look('font-style: oblique').isItalic, isTrue);
    expect(look('vertical-align: super').isRaised, isTrue);
    expect(look('text-align: center').isCentred, isTrue);
    expect(look('white-space: pre-wrap').isFixed, isTrue);
    expect(look('display: none; color: red; nonsense').isHidden, isTrue);
  });

  test('reads how large text is', () {
    const TextLook parent = (
      isBold: false,
      isItalic: false,
      isRaised: false,
      isCentred: false,
      isFixed: false,
      isHidden: false,
      size: 2,
    );
    for (final (size, wanted) in [
      ('1.5em', 3.0),
      ('1.5rem', 1.5),
      ('50%', 1.0),
      ('medium', 1.0),
      ('large', 1.2),
      ('x-large', 1.5), //
      ('xx-large', 2.0), ('12pt', 2.0), ('huge', 2.0),
    ]) {
      expect(look('font-size: $size', parent: parent).size, closeTo(wanted, 1e-9), reason: size);
    }
  });
}

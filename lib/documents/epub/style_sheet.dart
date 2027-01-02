/// How some text looks. What a book says about fonts, colours and distances is left out: the reader decides that.
typedef TextLook = ({
  bool isBold,
  bool isItalic,
  bool isRaised,
  bool isCentred,

  /// Whether spaces and the ends of lines are as they were written.
  bool isFixed,
  bool isHidden,

  /// How large it is next to ordinary text.
  double size,
});

const TextLook plainLook = (
  isBold: false,
  isItalic: false,
  isRaised: false,
  isCentred: false,
  isFixed: false,
  isHidden: false,
  size: 1,
);

/// The rules of the style sheets of a book for single tags and classes, which is how nearly all books say what is bold.
/// Programs that turn other files into ePubs often do not use `<b>` and `<h1>` at all.
final class StyleSheet {
  final _rules = <String, String>{};

  static final _comment = RegExp(r'/\*.*?\*/', dotAll: true);

  /// For some devices only, such as printers.
  static final _condition = RegExp(r'@media[^{}]*\{(?:[^{}]*\{[^{}]*\})*[^{}]*\}');
  static final _rule = RegExp(r'([^{}]+)\{([^{}]*)\}');

  /// `p`, `.title` or `p.title`
  static final _selector = RegExp(r'^[\w-]*(\.[\w-]+)?$');

  void add(String css) {
    final rules = css.replaceAll(_comment, '').replaceAll(_condition, '');
    for (final match in _rule.allMatches(rules)) {
      for (final selector in match[1]!.split(',')) {
        final name = selector.trim().toLowerCase();
        if (name.isEmpty || !_selector.hasMatch(name)) continue;
        _rules[name] = '${_rules[name] ?? ''};${match[2]}';
      }
    }
  }

  /// How the text in an element looks, if that around it looks like [parent].
  TextLook lookOf(String tag, Iterable<String> classes, String? style, {required TextLook parent}) {
    var look = _apply(_rules[tag], parent);
    for (final name in classes) {
      final lower = name.toLowerCase();
      look = _apply(_rules['$tag.$lower'], _apply(_rules['.$lower'], look));
    }
    return _apply(style, look);
  }

  static TextLook _apply(String? declarations, TextLook look) {
    if (declarations == null) return look;
    var (:isBold, :isItalic, :isRaised, :isCentred, :isFixed, :isHidden, :size) = look;
    for (final declaration in declarations.toLowerCase().split(';')) {
      final [name, ...rest] = declaration.split(':');
      final value = rest.join(':').replaceFirst('!important', '').trim();
      switch (name.trim()) {
        case 'font-weight':
          isBold = value.startsWith('bold') || (int.tryParse(value) ?? 0) >= 600;
        case 'font-style':
          isItalic = value == 'italic' || value == 'oblique';
        case 'vertical-align':
          isRaised = value == 'super' || value == 'text-top';
        case 'text-align':
          isCentred = value == 'center';
        case 'white-space':
          isFixed = value.startsWith('pre');
        case 'display':
          isHidden = isHidden || value == 'none';
        case 'font-size':
          size = _sizeOf(value, look.size);
      }
    }
    return (
      isBold: isBold,
      isItalic: isItalic,
      isRaised: isRaised,
      isCentred: isCentred,
      isFixed: isFixed,
      isHidden: isHidden,
      size: size,
    );
  }

  static double _sizeOf(String value, double parent) {
    final number = double.tryParse(RegExp(r'^[\d.]+').stringMatch(value) ?? '');
    return switch (value) {
      _ when number != null && value.endsWith('rem') => number,
      _ when number != null && value.endsWith('em') => number * parent,
      _ when number != null && value.endsWith('%') => number / 100 * parent,
      'medium' => 1,
      'large' => 1.2,
      'x-large' => 1.5,
      'xx-large' => 2,
      // Points and pixels say nothing without knowing how large the rest is.
      _ => parent,
    };
  }
}

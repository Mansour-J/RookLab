/// The letters for king, queen, rook, bishop and knight in other languages than English.
enum PieceLetters {
  german('KDTLS'),
  dutch('KDTLP'),
  french('RDTFC'),
  spanish('RDTAC'),
  portuguese('RDTBC'),
  polish('KHWGS'),
  czech('KDVSJ'),
  hungarian('KVBFH'),
  finnish('KDTLR');

  const PieceLetters(this._letters);

  final String _letters;

  static final _piece = RegExp(
    r'(?<![\p{L}\d])(\p{Lu})(?=[a-h]?[1-8]?[x:-]?[a-h][1-8])',
    unicode: true,
  );
  static final _promotion = RegExp(r'(?<=[a-h][18]=?)(\p{Lu})(?![\p{L}\d])', unicode: true);

  /// [moves] with English letters. What is no move stays as it is.
  String toEnglish(String moves) => moves
      .replaceAllMapped(_piece, (match) => _translate(match[1]!))
      .replaceAllMapped(_promotion, (match) => _translate(match[1]!));

  /// A letter that this language does not have is marked, so that nobody takes it for an English one.
  String _translate(String letter) {
    final index = _letters.indexOf(letter);
    return index < 0 ? '$letter$letter' : 'KQRBN'[index];
  }
}

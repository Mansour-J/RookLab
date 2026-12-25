/// What the tags of a game tell about it.
extension GameTitle on Map<String, String> {
  /// Who played, or null if that is not known.
  String? get players => _join([?this['White'], ?this['Black']], ' – ');

  /// Where and when, or null if that is not known.
  String? get occasion {
    // Unknown parts of a date are written as question marks.
    final date = this['Date']?.split('.').takeWhile((part) => !part.contains('?')).join('-');
    return _join([?this['Event'], if (date != null && date.isNotEmpty) date], ', ');
  }

  static String? _join(List<String> parts, String separator) =>
      parts.isEmpty ? null : parts.join(separator);
}

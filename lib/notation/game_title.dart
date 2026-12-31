import 'package:rooklab/chess/game_day.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/date_words.dart';

/// What the tags of a game tell about it.
extension GameTitle on Map<String, String> {
  /// Who played, or null if that is not known.
  String? get players => _join([?this['White'], ?this['Black']], ' – ');

  /// Where and when, or null if that is not known.
  String? occasion(AppLocalizations l10n) =>
      _join([?this['Event'], ?dateInWords(l10n, _day)], ', ');

  String? get _day => gameDay(this['Date'], this['UTCDate'], this['UTCTime']);

  static String? _join(List<String> parts, String separator) =>
      parts.isEmpty ? null : parts.join(separator);
}

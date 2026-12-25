import 'package:material_ui/material_ui.dart';

/// Colours that say how good a move or a game is. Nothing else in the app uses them.
extension ChessColors on ColorScheme {
  Color get blunder => _pick(const Color(0xFFB3261E), const Color(0xFFFFB4AB));

  Color get mistake => _pick(const Color(0xFF9A4600), const Color(0xFFFFB77C));

  Color get inaccuracy => _pick(const Color(0xFF735600), const Color(0xFFF0CB62));

  Color get goodMove => _pick(const Color(0xFF1C6B3C), const Color(0xFF93D8A6));

  /// The colour of a game that was played with this [accuracy], from 0 to 100.
  Color forAccuracy(double accuracy) => switch (accuracy) {
    >= 85 => goodMove,
    >= 70 => inaccuracy,
    >= 55 => mistake,
    _ => blunder,
  };

  Color _pick(Color light, Color dark) => brightness == Brightness.light ? light : dark;
}

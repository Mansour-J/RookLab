import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/l10n/app_localizations_en.dart';
import 'package:rooklab/sheets/paper.dart';
import 'package:rooklab/sheets/sheet.dart';
import 'package:rooklab/sheets/sheet_fonts.dart';
import 'package:rooklab/sheets/sheet_layout.dart';
import 'package:rooklab/sheets/sheet_page.dart';

/// Mate in one, from a game between people with accents in their names.
const mateInOne =
    '[White "Móricz, János"]\n[Black "Šimánek, Petr"]\n[Event "Žilina open"]\n[Date "2024.05.12"]\n'
    '[FEN "r1bqkb1r/pppp1ppp/2n2n2/4p2Q/2B1P3/8/PPPP1PPP/RNB1K1NR w KQkq - 4 4"]\n\n4. Qxf7# *';

/// Black is to move, and there are two things to say.
const backRank =
    '[FEN "6k1/5ppp/8/8/8/8/5PPP/3R2K1 b - - 0 1"]\n\n'
    r'{Look at the back rank.} 1... h6! (1... Kf8? 2. Rd8+ Ke7 3. Ra8 (3. Rh8 $4 Kd6)) 2. Rd8+ '
    '{and the king is safe} Kh7 *';

SheetEntry entryOf(String pgn, {String? title}) => (game: readGame(pgn).game, title: title);

/// The [entries] as they are on paper.
List<SheetPage> layOut(
  List<SheetEntry> entries,
  SheetFonts fonts, {
  SheetOptions options = const SheetOptions(),
  Paper paper = Paper.a4,
}) => layOutSheet(entries, options, paper: paper.size, fonts: fonts, l10n: AppLocalizationsEn());

extension PageToRead on SheetPage {
  /// Everything that is written on it, in the order in which it was put there.
  String get text => marks.whereType<SheetText>().map((it) => it.text).join(' ');

  int get pieces => marks.whereType<SheetPiece>().length;

  /// The lines to write on.
  Iterable<SheetLine> get lines => marks.whereType<SheetLine>();

  /// The boards, from the frames around them.
  List<SheetBox> get boards => [
    for (final mark in marks)
      if (mark case SheetBox(fill: null)) mark,
  ];
}

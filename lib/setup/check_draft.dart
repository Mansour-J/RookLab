import 'package:dartchess/dartchess.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/game_text_words.dart';
import 'package:rooklab/setup/position_draft.dart';

extension CheckDraft on PositionDraft {
  /// The position, or why it cannot occur in chess.
  ({Position? position, String? problem}) check(AppLocalizations l10n) {
    try {
      return (position: finish(), problem: null);
    } on GameTextException catch (exception) {
      return (position: null, problem: exception.explain(l10n));
    }
  }
}

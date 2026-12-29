import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// What two people typed as their names the last time. Empty for whoever has not.
final playerNameProviders = {
  Side.white: _nameUnder(PreferenceKey.playWhiteName),
  Side.black: _nameUnder(PreferenceKey.playBlackName),
};

SettingProvider<String> _nameUnder(PreferenceKey key) => SettingProvider(
  () => Setting.free(key, read: (text) => text, write: (name) => name, fallback: ''),
);

extension PlayerNames on GameSetup {
  /// What the player of [side] is called on the page. Somebody without a name is simply White or Black.
  String nameOf(Side side, AppLocalizations l10n) => switch (playerOf(side)) {
    Opponent(:final name) => name,
    Person() when this.side != null => l10n.you,
    Person(:final name) => name ?? side.inWords(l10n),
  };
}

extension SideInWords on Side {
  String inWords(AppLocalizations l10n) => this == Side.white ? l10n.white : l10n.black;
}

/// For screen readers, which do not see the king beside a [name].
String spokenName(String name, Side side, AppLocalizations l10n) {
  final sideInWords = side.inWords(l10n);
  return name == sideInWords ? name : '$name, $sideInWords';
}

final _space = RegExp(r'[\s\p{Cc}]+', unicode: true);

/// Whoever typed [text] as their name. It has to fit in one line of a PGN file.
Person personCalled(String text) {
  final name = text.replaceAll(_space, ' ').trim();
  return Person(name.isEmpty ? null : name);
}

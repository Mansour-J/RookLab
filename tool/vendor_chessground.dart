// Vendors the chessground package with only the artwork that RookLab uses.
//
//     dart tool/vendor_chessground.dart
//
// The published package bundles every Lichess piece set, and Flutter ships all assets a dependency
// declares. Some of those sets have no clear licence, so depending on the package directly would put
// them in every RookLab build. Two of the sets that we keep, staunty and monarchy, are not for commercial
// use (CC BY-NC-SA). Whoever wants to sell RookLab has to take them out.
//
// This copies the Dart code with the few changes in [_repairs], and keeps only the piece sets listed in
// [_pieceSets]. To
// upgrade, change [_version] and [_changedOn], run the tool and review the diff.
//
// To add a piece set, look up its author and licence in
// https://github.com/lichess-org/lila/blob/master/COPYING.md and add it to the list. If the licence has
// to be passed on in full, as MIT and Apache do, put it in `tool/licences`. Document the set in
// THIRD_PARTY_NOTICES.md and offer it in `lib/chessboard/piece_design.dart`.
import 'dart:io';

const _version = '11.1.2';

/// When the package was last changed for RookLab. The GPL requires a modified copy to state it.
const _changedOn = '2026-12-26';

/// The piece sets to keep, each with the attribution that the app shows among its licences.
///
/// `test/licensing_test.dart` checks that THIRD_PARTY_NOTICES.md documents them too.
const _pieceSets = {
  // chessground's own default, which its code refers to.
  'cburnett':
      'Designed by Colin M.L. Burnett.\n'
      'Licensed under the GNU General Public License, version 2 or (at your option) any later version.',
  'merida':
      'Designed by Armando Hernandez Marroquin.\n'
      'Licensed under the GNU General Public License, version 2 or (at your option) any later version.',
  'kosal':
      'Designed by Kosal Sen (https://github.com/philatype/kosal).\n'
      'Licensed under CC BY 4.0 (https://creativecommons.org/licenses/by/4.0/).\n'
      'Converted from SVG to WebP by the Lichess contributors.',
  'staunty':
      'Designed by sadsnake1.\n'
      'Licensed under CC BY-NC-SA 4.0 (https://creativecommons.org/licenses/by-nc-sa/4.0/), so not for '
      'commercial use.\n'
      'Converted from SVG to WebP by the Lichess contributors.',
  'monarchy':
      'Designed by slither77 (https://github.com/slither77).\n'
      'Licensed under CC BY-NC-SA 4.0 (https://creativecommons.org/licenses/by-nc-sa/4.0/), so not for '
      'commercial use.\n'
      'Converted from SVG to WebP by the Lichess contributors.',
  'celtic':
      'Designed by Maurizio Monge.\n'
      'Converted from SVG to WebP by the Lichess contributors.',
};

/// What we change in the code: the file, the old text and the new one.
const _repairs = [
  // A dragged piece is drawn at its place in the window. The nearest overlay is the one of the screen, which
  // begins to the right of the navigation, so there the piece was that far away from the pointer.
  (
    'lib/src/widgets/board.dart',
    'Overlay.of(context, debugRequiredFor: widget)',
    'Overlay.of(context, rootOverlay: true, debugRequiredFor: widget)',
  ),
];

const _target = 'third_party/chessground';

Future<void> main() async {
  if (!File('pubspec.yaml').existsSync()) {
    throw StateError('Run this from the root of the repository.');
  }

  final scratch = await Directory.systemTemp.createTemp('rooklab_vendor_');
  try {
    final unpack = await Process.run(Platform.resolvedExecutable, [
      'pub',
      'unpack',
      'chessground@$_version',
      '--no-resolve',
      '--output=${scratch.path}',
    ]);
    if (unpack.exitCode != 0) throw StateError('Could not download chessground:\n${unpack.stderr}');

    final source = Directory('${scratch.path}/chessground-$_version');
    final target = Directory(_target);
    if (target.existsSync()) target.deleteSync(recursive: true);

    for (final file in ['LICENSE', 'README.md', 'CHANGELOG.md']) {
      _copyFile(File('${source.path}/$file'), '$_target/$file');
    }
    _copyDirectory(Directory('${source.path}/lib'), '$_target/lib');
    for (final (path, before, after) in _repairs) {
      final file = File('$_target/$path');
      final code = file.readAsStringSync();
      if (!code.contains(before)) {
        throw StateError('$path has changed. Is this still needed: $after?');
      }
      file.writeAsStringSync(code.replaceAll(before, after));
    }
    for (final set in _pieceSets.keys) {
      final assets = Directory('${source.path}/assets/piece_sets/$set');
      if (!assets.existsSync()) throw StateError('chessground has no piece set named "$set".');
      _copyDirectory(assets, '$_target/assets/piece_sets/$set');
    }

    File('$_target/NOTICES')
        .writeAsStringSync(_notices(licence: File('${source.path}/LICENSE').readAsStringSync()));
    File('$_target/pubspec.yaml').writeAsStringSync(_pubspec);
    File('$_target/ROOKLAB_CHANGES.md').writeAsStringSync(_changes);
    stdout.writeln('Vendored chessground $_version with: ${_pieceSets.keys.join(', ')}.');
  } finally {
    await scratch.delete(recursive: true);
  }
}

/// What the app shows on its licence page for this package. Flutter prefers this file to LICENSE,
/// and prescribes the format.
String _notices({required String licence}) => [
  'chessground\n\n$licence',
  for (final MapEntry(key: set, value: attribution) in _pieceSets.entries)
    ['$set chess pieces', attribution, ?_licenceOf(set)].join('\n\n'),
].map((notice) => '${notice.trimRight()}\n').join('${'-' * 80}\n');

String? _licenceOf(String set) {
  final file = File('tool/licences/$set.txt');
  return file.existsSync() ? file.readAsStringSync() : null;
}

String get _pubspec =>
    '''
# Generated by tool/vendor_chessground.dart. See ROOKLAB_CHANGES.md.
name: chessground
description: Chess board UI developed for lichess.org, with only some of its artwork.
version: $_version
repository: https://github.com/lichess-org/flutter-chessground
publish_to: none

environment:
  sdk: '>=3.7.0 <4.0.0'
  flutter: ">=3.29.0"

dependencies:
  dartchess: ^0.15.0
  flutter:
    sdk: flutter
  meta: ^1.18.0

flutter:
  assets:
${_pieceSets.keys.map((set) => '    - assets/piece_sets/$set/').join('\n')}
''';

String get _changes =>
    '''
# Changes made for RookLab

This is chessground $_version by the Lichess contributors, licensed under GPL-3.0 (see `LICENSE`).
It was modified for RookLab on $_changedOn, by `tool/vendor_chessground.dart`:

- All board textures were removed, and all piece sets except these:
  ${_pieceSets.keys.map((set) => '`$set`').join(', ')}.
  Not all of the artwork in the original package has a clear licence.
- The example app, the tests and the Swift package were left out.
- `pubspec.yaml` was replaced to declare only the remaining assets.
- `NOTICES` was added, with the attribution of the remaining piece sets.
- A dragged piece is drawn in the root overlay, in `lib/src/widgets/board.dart`. In the nearest one it was
  drawn away from the pointer when that did not begin at the corner of the window.

The Dart code in `lib/` is otherwise unmodified. It still names the removed piece sets and textures, which
cannot be used: RookLab only refers to artwork through `lib/chessboard/piece_design.dart`.

Do not edit these files by hand. Change the tool and run it again.
''';

void _copyFile(File source, String target) {
  File(target).parent.createSync(recursive: true);
  source.copySync(target);
}

void _copyDirectory(Directory source, String target) {
  for (final entity in source.listSync(recursive: true)) {
    if (entity is File) _copyFile(entity, '$target${entity.path.substring(source.path.length)}');
  }
}

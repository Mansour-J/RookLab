// Guards the dependency rules in ARCHITECTURE.md.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The folders that every feature may use.
const _shared = {
  'bots',
  'chess',
  'chessboard',
  'design',
  'documents',
  'downloads',
  'engine',
  'exercises',
  'insights',
  'l10n',
  'library',
  'maia',
  'marks',
  'notation',
  'online',
  'own_puzzles',
  'pictures',
  'scanner',
  'setup',
  'share',
  'sheets',
  'signals',
  'statistics',
  'storage',
  'studies',
  'training',
  'updates',
};

/// What the code in each folder of `lib` may import, besides its own folder. Anything that is not
/// listed is forbidden.
const _allowed = <String, Set<String>>{
  // The rules of chess know nothing of Flutter, so that they can be tested and used anywhere.
  'chess': {'package:dartchess/'},
  'design': {'package:flutter/', 'package:material_ui/'},
  'chessboard': {
    'package:chessground/',
    'package:dartchess/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:material_ui/',
    'chess',
    'design',
    'signals',
    'storage',
  },
  'signals': {
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:flutter_soloud/',
    'storage',
  },
  'storage': {
    'package:file_selector/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:path_provider/',
    'package:shared_preferences/',
    'package:sqlite3/',
    'chess',
  },
  'documents': {
    'package:archive/',
    'package:clock/',
    'package:crypto/',
    'package:dartchess/',
    'package:ffi/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:html/',
    'package:path_provider/',
    'package:pdfium_flutter/',
    'chess',
    'scanner',
    'storage',
  },
  'downloads': {
    'package:crypto/',
    'package:flutter_riverpod/',
    'package:material_ui/',
    'package:path_provider/',
    'l10n',
    'online',
  },
  'updates': {
    'package:crypto/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:path_provider/',
    'online',
  },
  'engine': {
    'package:dartchess/',
    'package:flutter_riverpod/',
    'package:multistockfish/',
    'downloads',
    'storage',
  },
  'maia': {'package:dartchess/', 'package:flutter_riverpod/', 'downloads'},
  'bots': {'package:dartchess/', 'package:flutter_riverpod/', 'maia'},
  'library': {
    'package:clock/',
    'package:dartchess/',
    'package:flutter_riverpod/',
    'package:sqlite3/',
    'chess',
    'downloads',
    'engine',
    'online',
    'storage',
  },
  'online': {
    'package:clock/',
    'package:dartchess/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'chess',
    'storage',
  },
  'training': {
    'package:dartchess/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'chess',
    'downloads',
    'library',
    'storage',
    'studies',
  },
  'own_puzzles': {
    'package:dartchess/',
    'package:flutter_riverpod/',
    'chess',
    'downloads',
    'engine',
    'insights',
    'library',
    'online',
    'storage',
    'training',
  },
  'insights': {
    'package:dartchess/',
    'package:flutter_riverpod/',
    'chess',
    'engine',
    'library',
    'storage',
    'training',
  },
  'scanner': {'package:dartchess/', 'package:flutter/', 'package:flutter_riverpod/', 'chess'},
  'pictures': {
    'package:file_selector/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:image_picker/',
    'scanner',
  },
  'sheets': {
    'package:dartchess/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:path_parsing/',
    'package:pdf/',
    'chess',
    'chessboard',
    'l10n',
    // Moves are written as everywhere else.
    'notation',
    'storage',
  },
  'studies': {
    'package:clock/',
    'package:dartchess/',
    'package:flutter_riverpod/',
    'chess',
    'engine',
    'storage',
  },
  'statistics': {
    'package:clock/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'bots',
    'design',
    'downloads',
    'online',
    'storage',
    'training',
    'updates',
  },
  'notation': {
    'package:dartchess/',
    'package:flutter/',
    'package:material_ui/',
    'chess',
    'design',
    'engine',
    'l10n',
  },
  // Gives a position to other people, apps and sites.
  'share': {
    'package:chessground/',
    'package:dartchess/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:material_ui/',
    'chess',
    'chessboard',
    'design',
    'l10n',
    'notation',
    'pictures',
    'storage',
    'training',
    'updates',
  },
  // Somebody sets up a position, or corrects one.
  'setup': {
    'package:dartchess/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:material_ui/',
    'chess',
    'chessboard',
    'design',
    'l10n',
    'notation',
  },
  'marks': {
    'package:dartchess/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:material_ui/',
    'chess',
    'chessboard',
    'downloads',
    'engine',
    'insights',
    'l10n',
    'notation',
    'storage',
  },
  'exercises': {
    'package:dartchess/',
    'package:flutter/',
    'package:flutter_riverpod/',
    'package:material_ui/',
    'chess',
    'chessboard',
    'design',
    'downloads',
    'engine',
    'insights',
    'l10n',
    'library',
    'marks',
    'notation',
    'signals',
    'studies',
    'training',
  },
  // Features build on everything above, but never on each other or on the app.
  'features/*': {'package:', ..._shared},
  // This is where everything comes together.
  'app': {'package:', 'features', ..._shared},
  '': {'package:flutter/', 'app'},
};

final _import = RegExp(r"^(?:import|export) '([^']+)'", multiLine: true);

void main() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .map((file) => file.path.replaceAll(r'\', '/').substring('lib/'.length))
      // Generated.
      .where((path) => !path.startsWith('l10n/'))
      .toList();

  test('finds the source files', () => expect(files, contains('main.dart')));

  for (final path in files) {
    test('$path imports only what it may', () {
      final folder = _folderOf(path);
      final rule = _allowed[folder.startsWith('features/') ? 'features/*' : folder];
      expect(rule, isNotNull, reason: 'Add a rule for lib/$folder, here and in ARCHITECTURE.md.');

      for (final match in _import.allMatches(File('lib/$path').readAsStringSync())) {
        final target = match[1]!;
        if (target.startsWith('dart:')) {
          expect(
            folder == 'chess' && {'dart:ui', 'dart:io'}.contains(target),
            isFalse,
            reason: '$path imports $target',
          );
          continue;
        }
        const own = 'package:rooklab/';
        final isAllowed = target.startsWith(own)
            ? _folderOf(target.substring(own.length)) == folder ||
                  rule!.contains(target.substring(own.length).split('/').first)
            : rule!.any((prefix) => prefix.startsWith('package:') && target.startsWith(prefix));
        expect(isAllowed, isTrue, reason: '$path imports $target');
      }
    });
  }
}

/// The folder that the rules are about: `features/board` for a feature, otherwise the first one.
String _folderOf(String path) {
  final parts = path.split('/')..removeLast();
  if (parts.isEmpty) return '';
  return parts.first == 'features' ? parts.take(2).join('/') : parts.first;
}

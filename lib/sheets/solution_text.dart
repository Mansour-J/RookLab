import 'package:dartchess/dartchess.dart' show Side;
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/notation/figurines.dart';
import 'package:rooklab/notation/move_words.dart';

/// A piece of text that stays in one line.
typedef SolutionWord = ({String text, bool isMainLine});

/// The moves after [start] as running text, with what is written about them. Variations are in brackets, right after the
/// move that they could have replaced.
List<SolutionWord> solutionOf(GameNode start) =>
    (_Writer()
          ..writeWords(start.words)
          ..writeLine(start, isMainLine: true))
        .words;

class _Writer {
  final words = <SolutionWord>[];

  /// Black's moves only have a number if something comes between them and the move of White.
  var _needsNumber = true;

  void writeWords(String text) {
    if (text.isEmpty) return;
    words.addAll([for (final word in text.split(' ')) (text: word, isMainLine: false)]);
    _needsNumber = true;
  }

  void _writeMove(MoveNode move, {required bool isMainLine}) {
    writeWords(move.startingWords);
    final hasNumber = _needsNumber || move.side == Side.white;
    words.add((
      text: '${hasNumber ? move.numberedFigurine : move.figurine}${move.signs}',
      isMainLine: isMainLine,
    ));
    _needsNumber = false;
    writeWords(move.words);
  }

  /// A line can be hundreds of moves long, so only variations are recursive.
  void writeLine(GameNode node, {required bool isMainLine}) {
    while (node.children.isNotEmpty) {
      final [next, ...variations] = node.children;
      _writeMove(next, isMainLine: isMainLine);
      for (final variation in variations) {
        _needsNumber = true;
        final first = words.length;
        _writeMove(variation, isMainLine: false);
        writeLine(variation, isMainLine: false);
        words[first] = (text: '(${words[first].text}', isMainLine: false);
        words.last = (text: '${words.last.text})', isMainLine: false);
        _needsNumber = true;
      }
      node = next;
    }
  }
}

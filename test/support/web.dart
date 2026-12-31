import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:rooklab/online/online_game.dart';

/// Answers with what is in [pages], and remembers what it was asked.
class FakeWeb {
  /// The answers by the start of the address, the most exact first.
  final pages = <String, String>{};

  /// The answers that are no text.
  final pictures = <String, Uint8List>{};

  final asked = <Uri>[];

  /// The fields of every form, whether it was taken or not.
  final sent = <Map<String, String>>[];

  /// Holds back the answer to a question until it is complete.
  Completer<void>? answering;

  /// Holds back the answer to a form until it is complete.
  Completer<void>? sending;

  /// Why nothing can be loaded or sent, if that is so.
  OnlineProblem? problem;

  Future<String> getText(Uri address, {String accept = ''}) async {
    asked.add(address);
    await answering?.future;
    if (problem case final problem?) throw OnlineException(problem);
    for (final MapEntry(key: start, value: text) in pages.entries) {
      if ('$address'.startsWith(start)) return text;
    }
    throw const OnlineException(OnlineProblem.noSuchPlayer);
  }

  Future<Uint8List> getBytes(Uri address, {String accept = ''}) async {
    asked.add(address);
    if (problem case final problem?) throw OnlineException(problem);
    return pictures['$address'] ?? (throw const OnlineException(OnlineProblem.noSuchPlayer));
  }

  Future<void> sendForm(Uri address, Map<String, String> fields) async {
    asked.add(address);
    sent.add(fields);
    await sending?.future;
    if (problem case final problem?) throw OnlineException(problem);
  }
}

/// A line of Lichess' answer.
String lichessGame({
  required String id,
  String white = 'Ada',
  String black = 'Bob',
  String? winner = 'white',
  String timeControl = '180+2',
  int createdAt = 1766700000000,
  String variant = 'standard',
  String status = 'mate',
  String moves = '1. e4 e5 2. Qh5 Nc6 3. Bc4 Nf6 4. Qxf7#',
}) {
  final result = switch (winner) {
    'white' => '1-0',
    'black' => '0-1',
    _ => '1/2-1/2',
  };
  return jsonEncode({
    'id': id,
    'variant': variant,
    'status': status,
    'createdAt': createdAt,
    'players': {
      'white': {
        'user': {'name': white, 'id': white.toLowerCase()},
        'rating': 1512,
      },
      'black': {
        'user': {'name': black, 'id': black.toLowerCase()},
        'rating': 1498,
      },
    },
    'winner': ?winner,
    'pgn':
        '[Event "Rated blitz game"]\n[Site "https://lichess.org/game/$id"]\n[Date "2025.12.25"]\n'
        '[White "$white"]\n[Black "$black"]\n[Result "$result"]\n[TimeControl "$timeControl"]\n\n'
        '$moves $result\n',
  });
}

/// A game in a month of Chess.com.
Map<String, Object> chessComGame({
  required int id,
  String white = 'Ada',
  String black = 'Bob',
  String whiteResult = 'win',
  String blackResult = 'checkmated',
  String rules = 'chess',
  int? endTime,
}) => {
  // Not the address that is in the PGN.
  'url': 'https://www.chess.com/game/live/$id',
  'rules': rules,
  'end_time': endTime ?? 1766700000 + id,
  'white': {'username': white, 'rating': 900, 'result': whiteResult},
  'black': {'username': black, 'rating': 950, 'result': blackResult},
  'pgn':
      '[Event "Live Chess"]\n[Site "Chess.com"]\n[Date "2025.12.25"]\n[White "$white"]\n'
      '[Black "$black"]\n[Result "1-0"]\n[TimeControl "600"]\n'
      '[Link "https://www.chess.com/game/live/uuid-$id"]\n\n'
      '1. e4 {[%clk 0:09:58]} 1... e5 {[%clk 0:09:57]} 2. Nf3 {[%clk 0:09:50]} 1-0\n',
};

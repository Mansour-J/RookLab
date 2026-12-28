import 'dart:isolate';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/bots/bot.dart';

/// Asks a program of the past for its move after [moves] from [start].
typedef AskClassic = Future<Move> Function(
  Classic classic,
  Position start,
  List<Move> moves, {
  required int level,
});

/// The programs of the past. Tests replace them.
final classicsProvider = Provider<AskClassic>((ref) => _askInBackground);

/// The highest levels take a second or two.
Future<Move> _askInBackground(
  Classic classic,
  Position start,
  List<Move> moves, {
  required int level,
}) => Isolate.run(() => classic.choose(start, moves, level: level, random: math.Random()));

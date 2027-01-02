import 'dart:async';

import 'package:dartchess/dartchess.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/features/books/book_settings.dart';
import 'package:rooklab/features/books/book_shelf.dart';
import 'package:rooklab/features/books/book_text.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/storage/book_table.dart';
import 'package:rooklab/storage/database.dart';

/// Which game of which book. The first game is 1.
typedef BookPlace = ({String book, int number});

/// What came of the last guess.
sealed class Guess {
  const Guess(this.move);

  /// What the user has played.
  final MoveNode move;
}

/// The book has nothing about this move.
final class WrongGuess extends Guess {
  const WrongGuess(super.move);
}

/// The book gives another move, but also says something about this one.
final class AlsoInBook extends Guess {
  const AlsoInBook(super.move);
}

final class ReaderState {
  const ReaderState({
    required this.game,
    this.problem,
    this.firstIllegalMove,
    this.shortenedVariations = 0,
    this.orientation = Side.white,
    this.isPlaying = false,
    this.isGuessing = false,
    this.guess,
    this.found = 0,
    this.missed = 0,
  });

  final Game game;

  /// Why the game cannot be shown. Then [game] is empty.
  final GameTextException? problem;

  /// The move of the main line that could not be read, with its number.
  final String? firstIllegalMove;

  final int shortenedVariations;

  final Side orientation;

  /// Whether the book turns its own pages.
  final bool isPlaying;

  /// Whether the user has to find the next move.
  final bool isGuessing;

  final Guess? guess;

  /// How many moves the user has found at the first attempt, and how many not.
  final int found;
  final int missed;

  ReaderState copyWith({
    Game? game,
    Side? orientation,
    bool? isPlaying,
    bool? isGuessing,
    Guess? Function()? guess,
    int? found,
    int? missed,
  }) => ReaderState(
    game: game ?? this.game,
    problem: problem,
    firstIllegalMove: firstIllegalMove,
    shortenedVariations: shortenedVariations,
    orientation: orientation ?? this.orientation,
    isPlaying: isPlaying ?? this.isPlaying,
    isGuessing: isGuessing ?? this.isGuessing,
    guess: guess == null ? this.guess : guess(),
    found: found ?? this.found,
    missed: missed ?? this.missed,
  );
}

/// A game of a book while it is read. Null if there is no such game.
final readerProvider = NotifierProvider.autoDispose
    .family<ReaderController, ReaderState?, BookPlace>(ReaderController.new);

class ReaderController extends Notifier<ReaderState?> {
  ReaderController(this._place);

  final BookPlace _place;

  Timer? _next;
  Timer? _save;

  /// Whether the user has already tried a wrong move here, or has seen the right one.
  bool _hasMissed = false;

  /// Long enough to see the own move arrive before the other side answers.
  static const _pause = Duration(milliseconds: 500);

  @override
  ReaderState? build() {
    final table = BookTable(ref.watch(databaseProvider));
    final stored = table.readGame(_place.book, _place.number);
    if (stored == null) return null;

    void save() =>
        table.setPlace(_place.book, _place.number, _lastPath.join(' '), now: DateTime.now());
    _write = save;
    ref.onDispose(() {
      _next?.cancel();
      if (_save?.isActive ?? false) {
        _save!.cancel();
        save();
      }
    });

    ReaderState state;
    try {
      final reading = readBookGame(stored.pgn);
      final path = [
        for (final index in stored.path?.split(' ') ?? const <String>[]) ?int.tryParse(index),
      ];
      final start = reading.game.start.position;
      state = ReaderState(
        game: reading.game.goAlong(path),
        firstIllegalMove: reading.firstIllegalMove,
        shortenedVariations: reading.shortenedVariations,
        // Whoever solves a position from a book looks at it from the side that is to move.
        orientation: start == Chess.initial ? Side.white : start.turn,
      );
    } on GameTextException catch (problem) {
      state = ReaderState(game: Game(), problem: problem);
    }
    _lastPath = state.game.path;
    // Not while the page is being built.
    Future.microtask(() {
      if (ref.mounted) {
        ref.read(bookShelfProvider.notifier).open(_place.book, _place.number, _lastPath.join(' '));
      }
    });
    return state;
  }

  List<int> _lastPath = const [];
  void Function()? _write;

  /// Goes somewhere, and remembers the place a moment later.
  void _open(Game game) {
    state = state!.copyWith(game: game, guess: () => null);
    _hasMissed = false;
    _lastPath = game.path;
    _save?.cancel();
    _save = Timer(const Duration(milliseconds: 600), () => _write?.call());
    if (state!.isPlaying) _turnSoon();
    if (state!.isGuessing) _answerSoon();
  }

  /// Whoever goes somewhere by hand does not want the book to go on by itself.
  void _goTo(Game Function(Game game) change) {
    final state = this.state;
    if (state == null) return;
    pause();
    _next?.cancel();
    final game = change(state.game);
    if (!identical(game.current, state.game.current)) _open(game);
  }

  void goTo(GameNode node) => _goTo((game) => game.goTo(node));
  void back() => _goTo((game) => game.back());
  void forward() => _goTo((game) => game.forward());
  void toStart() => _goTo((game) => game.toStart());
  void toEnd() => _goTo((game) => game.toEnd());

  /// Those of the steps that there are.
  MoveSteps stepsIn(ReaderState state) {
    // Whoever guesses would see the answers.
    final canGoOn = !state.game.isAtEnd && !state.isGuessing;
    return (
      toStart: state.game.isAtStart ? null : toStart,
      back: state.game.isAtStart ? null : back,
      forward: canGoOn ? forward : null,
      toEnd: canGoOn ? toEnd : null,
    );
  }

  void flip() => state = state?.copyWith(orientation: state!.orientation.opposite);

  /// Goes to the next page after a while, and so on until the end.
  void play() {
    final state = this.state;
    if (state == null || state.isPlaying) return;
    stopGuessing();
    this.state = this.state!.copyWith(isPlaying: true);
    // At the end there is nothing left, so begin again.
    if (_after(state.game) == null) {
      _open(state.game.toStart());
    } else {
      _turnSoon();
    }
  }

  void pause() {
    if (state?.isPlaying != true) return;
    _next?.cancel();
    state = state!.copyWith(isPlaying: false);
  }

  /// The move that comes next when the book turns its own pages.
  MoveNode? _after(Game game) {
    if (!ref.read(bookPlaysVariationsProvider)) return game.current.children.firstOrNull;
    final all = movesInReadingOrder(game.start);
    if (game.isAtStart) return all.firstOrNull;
    final index = all.indexWhere((move) => identical(move, game.current));
    return all.elementAtOrNull(index + 1);
  }

  void _turnSoon() {
    _next?.cancel();
    final game = state!.game;
    final next = _after(game);
    if (next == null) {
      state = state!.copyWith(isPlaying: false);
      return;
    }
    // What is written here takes time to read.
    final reading = Duration(milliseconds: game.current.words.length * 45);
    final pause = Duration(seconds: ref.read(bookPaceProvider)) + reading;
    _next = Timer(pause, () => _open(game.goTo(next)));
  }

  void guess() {
    if (state == null || state!.isGuessing) return;
    pause();
    state = state!.copyWith(isGuessing: true, found: 0, missed: 0, guess: () => null);
    _open(state!.game.isAtEnd ? state!.game.toStart() : state!.game);
  }

  void stopGuessing() {
    if (state?.isGuessing != true) return;
    _next?.cancel();
    state = state!.copyWith(isGuessing: false, guess: () => null);
  }

  /// Whether the user has to find the next move.
  bool isUsersTurn(ReaderState state) {
    final next = state.game.current.children.firstOrNull;
    if (!state.isGuessing || next == null || next.isNullMove) return false;
    return switch (ref.read(bookGuessesProvider)) {
      BookGuesses.both => true,
      BookGuesses.white => next.side == Side.white,
      BookGuesses.black => next.side == Side.black,
    };
  }

  void _answerSoon() {
    _next?.cancel();
    final game = state!.game;
    if (game.isAtEnd || isUsersTurn(state!)) return;
    _next = Timer(_pause, () => _open(game.forward()));
  }

  void showMove() {
    if (!isUsersTurn(state!)) return;
    if (!_hasMissed) state = state!.copyWith(missed: state!.missed + 1);
    _open(state!.game.forward());
  }

  /// A move that the user has made on the board.
  void playMove(Move move) {
    final state = this.state;
    if (state == null) return;
    final game = state.game;
    final played = game.position.normalizeMove(move);
    final index = game.current.children.indexWhere((child) => child.move == played);
    if (!state.isGuessing) {
      if (index >= 0) goTo(game.current.children[index]);
      return;
    }
    if (!isUsersTurn(state)) return;
    if (index == 0) {
      this.state = _hasMissed ? state : state.copyWith(found: state.found + 1);
      _open(game.forward());
      return;
    }
    final node = Game(game.position).play(played).moves.single;
    if (index > 0) {
      // Good enough not to count as a mistake, but the game goes on with the other move.
      this.state = state.copyWith(guess: () => AlsoInBook(node));
      return;
    }
    ref.read(signalsProvider).give(Signal.wrong);
    this.state = state.copyWith(
      guess: () => WrongGuess(node),
      missed: _hasMissed ? null : state.missed + 1,
    );
    _hasMissed = true;
  }
}

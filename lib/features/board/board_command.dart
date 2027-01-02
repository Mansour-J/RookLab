import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/annotations.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/chess/game_status.dart';
import 'package:rooklab/chess/game_text.dart';
import 'package:rooklab/design/hold_button.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/board/analysis.dart';
import 'package:rooklab/features/board/board_controller.dart';
import 'package:rooklab/features/board/board_location.dart';
import 'package:rooklab/features/board/board_menu.dart';
import 'package:rooklab/features/board/board_threat.dart';
import 'package:rooklab/features/board/note_dialog.dart';
import 'package:rooklab/features/board/solution_dialog.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/analyse_game.dart';
import 'package:rooklab/library/choose_games.dart';
import 'package:rooklab/library/find_games.dart';
import 'package:rooklab/marks/mark.dart';
import 'package:rooklab/marks/mark_settings.dart';
import 'package:rooklab/notation/copy_text.dart';
import 'package:rooklab/notation/game_title.dart';
import 'package:rooklab/notation/load_dialog.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/pictures/scan_page.dart';
import 'package:rooklab/share/share_position.dart';
import 'package:rooklab/sheets/open_sheet.dart';
import 'package:rooklab/studies/keep_studies.dart';
import 'package:rooklab/studies/open_study.dart';
import 'package:rooklab/training/openings.dart';

/// Everything that can be done on the Board screen, besides moving pieces. The buttons, the menu and
/// the keyboard all go through here.
enum BoardCommand {
  back([SingleActivator(LogicalKeyboardKey.arrowLeft)], isForEditing: true),
  forward([SingleActivator(LogicalKeyboardKey.arrowRight)], isForEditing: true),
  previousVariation([SingleActivator(LogicalKeyboardKey.arrowUp)], isForEditing: true),
  nextVariation([SingleActivator(LogicalKeyboardKey.arrowDown)], isForEditing: true),
  toStart([SingleActivator(LogicalKeyboardKey.home)], isForEditing: true),
  toEnd([SingleActivator(LogicalKeyboardKey.end)], isForEditing: true),
  flip([SingleActivator(LogicalKeyboardKey.keyF, control: true, includeRepeats: false)]),
  engine([SingleActivator(LogicalKeyboardKey.keyE, control: true, includeRepeats: false)]),
  threat([SingleActivator(LogicalKeyboardKey.keyT, control: true, includeRepeats: false)]),
  marks([]),
  analyse([SingleActivator(LogicalKeyboardKey.keyR, control: true, includeRepeats: false)]),
  playBestMove([SingleActivator(LogicalKeyboardKey.keyB, control: true, includeRepeats: false)]),
  undo([SingleActivator(LogicalKeyboardKey.keyZ, control: true)], isForEditing: true),
  redo([
    SingleActivator(LogicalKeyboardKey.keyY, control: true),
    SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true),
  ], isForEditing: true),
  newGame([SingleActivator(LogicalKeyboardKey.keyN, control: true, includeRepeats: false)]),
  load([SingleActivator(LogicalKeyboardKey.keyO, control: true, includeRepeats: false)]),
  paste([
    SingleActivator(LogicalKeyboardKey.keyV, control: true, includeRepeats: false),
  ], isForEditing: true),
  copyGame([
    SingleActivator(LogicalKeyboardKey.keyC, control: true, includeRepeats: false),
  ], isForEditing: true),
  editPosition([SingleActivator(LogicalKeyboardKey.keyP, control: true, includeRepeats: false)]),
  newChess960([]),
  copyPosition([
    SingleActivator(LogicalKeyboardKey.keyC, control: true, shift: true, includeRepeats: false),
  ]),
  annotate([SingleActivator(LogicalKeyboardKey.keyM, control: true, includeRepeats: false)]),
  draw([SingleActivator(LogicalKeyboardKey.keyD, control: true, includeRepeats: false)]),
  findGames([]),
  keepStudy([SingleActivator(LogicalKeyboardKey.keyS, control: true, includeRepeats: false)]),
  solution([]),
  share([]),
  sheet([]),
  makeMainLine([]),
  delete([]),
  typeMove([]),
  showKeys([SingleActivator(LogicalKeyboardKey.f1, includeRepeats: false)]);

  const BoardCommand(this._keys, {this.isForEditing = false});

  /// As they are on Windows and Linux.
  final List<SingleActivator> _keys;

  /// Whether the keys do something else while text is being edited.
  final bool isForEditing;

  /// Where the keys of a Mac differ in more than the Command key.
  static const _onMac = {
    toStart: [
      SingleActivator(LogicalKeyboardKey.arrowLeft, meta: true),
      SingleActivator(LogicalKeyboardKey.home),
    ],
    toEnd: [
      SingleActivator(LogicalKeyboardKey.arrowRight, meta: true),
      SingleActivator(LogicalKeyboardKey.end),
    ],
    redo: [SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true)],
  };

  /// The keys for this on [platform]. The first is the one to tell people about.
  List<SingleActivator> keysOn(TargetPlatform platform) => switch (platform) {
    TargetPlatform.macOS || TargetPlatform.iOS =>
      _onMac[this] ??
          [
            for (final key in _keys)
              SingleActivator(
                key.trigger,
                meta: key.control,
                shift: key.shift,
                includeRepeats: key.includeRepeats,
              ),
          ],
    _ => _keys,
  };

  IconData? get icon => switch (this) {
    back => Icons.chevron_left,
    forward => Icons.chevron_right,
    toStart => Icons.first_page,
    toEnd => Icons.last_page,
    flip => Icons.swap_vert,
    engine => Icons.memory,
    threat => Icons.gpp_maybe_outlined,
    marks => Icons.tips_and_updates_outlined,
    editPosition => Icons.edit_outlined,
    newChess960 => Icons.shuffle,
    analyse => Icons.query_stats,
    undo => Icons.undo,
    redo => Icons.redo,
    newGame => Icons.add,
    load => Icons.file_open_outlined,
    copyGame || copyPosition => Icons.copy,
    annotate => Icons.edit_note,
    draw => Icons.draw_outlined,
    findGames => Icons.manage_search,
    keepStudy => Icons.bookmark_add_outlined,
    solution => Icons.lightbulb_outline,
    share => Icons.share_outlined,
    sheet => Icons.print_outlined,
    makeMainLine => Icons.vertical_align_top,
    delete => Icons.delete_outline,
    typeMove || showKeys => Icons.keyboard_outlined,
    // Only for the keyboard.
    previousVariation || nextVariation || paste || playBestMove => null,
  };

  String label(AppLocalizations l10n) => switch (this) {
    back => l10n.previousMove,
    forward => l10n.nextMove,
    previousVariation => l10n.previousVariation,
    nextVariation => l10n.nextVariation,
    toStart => l10n.firstPosition,
    toEnd => l10n.lastPosition,
    flip => l10n.flipBoard,
    engine => l10n.engine,
    threat => l10n.showThreat,
    marks => l10n.marks,
    editPosition => l10n.editPosition,
    newChess960 => l10n.newChess960,
    analyse => l10n.analyseThisGame,
    playBestMove => l10n.playBestMove,
    undo => l10n.undo,
    redo => l10n.redo,
    newGame => l10n.newGame,
    load => l10n.load,
    paste => l10n.pasteGame,
    copyGame => l10n.copyGame,
    copyPosition => l10n.copyPosition,
    annotate => l10n.annotate,
    draw => l10n.drawOnBoard,
    findGames => l10n.findInGames,
    keepStudy => l10n.studyKeep,
    solution => l10n.studySolution,
    share => l10n.shareTitle,
    sheet => l10n.sheetOfPosition,
    makeMainLine => l10n.makeMainLine,
    delete => l10n.deleteMoves,
    typeMove => l10n.typeMove,
    showKeys => l10n.keyboardShortcuts,
  };

  /// The label, with the keys behind it where there is a keyboard.
  String tooltip(BuildContext context) => withKey(
    context,
    label(AppLocalizations.of(context)),
    keysOn(Theme.of(context).platform).firstOrNull,
  );

  /// Whether this would change anything.
  bool isPossible(BoardState state) => switch (this) {
    back || toStart || delete => !state.game.isAtStart,
    forward || toEnd => !state.game.isAtEnd,
    undo => state.earlier.isNotEmpty,
    redo => state.later.isNotEmpty,
    newGame => !state.isNewGame,
    makeMainLine => !state.game.isMainLine,
    analyse => state.game.start.children.isNotEmpty,
    solution => state.game.status is GameOngoing,
    _ => true,
  };

  Future<void> run(BuildContext context, WidgetRef ref) async {
    final controller = ref.read(boardControllerProvider.notifier);
    final l10n = AppLocalizations.of(context);
    switch (this) {
      case back:
        controller.back();
      case forward:
        controller.forward();
      case previousVariation:
        controller.previousVariation();
      case nextVariation:
        controller.nextVariation();
      case toStart:
        controller.toStart();
      case toEnd:
        controller.toEnd();
      case flip:
        controller.flip();
      case engine:
        final isOn = ref.read(engineIsOnProvider);
        await ref.read(engineIsOnProvider.notifier).select(!isOn);
      case threat:
        final settings = ref.read(markSettingsProvider.notifier);
        await (ref.read(showsThreatProvider)
            ? settings.turn(MarkKind.bestMove, isOn: false)
            : settings.turnOnAt(MarkPlace.analysing, MarkKind.bestMove));
      case marks:
        context.go(marksLocation);
      case editPosition:
        context.go(editorLocation);
      case newChess960:
        controller.load(Game(Chess960.start(math.Random().nextInt(Chess960.count))));
      case analyse:
        ref.read(analyseGameProvider)(ref.read(boardControllerProvider).game.toStart());
      case playBestMove:
        if (!ref.read(engineIsOnProvider)) return;
        final best = ref.read(analysisProvider).evaluation?.best;
        if (best != null) controller.play(best.moves.first);
      case undo:
        controller.undo();
      case redo:
        controller.redo();
      case newGame:
        controller.newGame();
      case load || paste:
        // A picture needs no dialog.
        if (this == paste && await ref.read(openPastedPictureProvider)()) return;
        if (!context.mounted) return;
        final game = await showLoadDialog(
          context,
          paste: this == paste,
          chooseFiles: ref.read(chooseGameTextsProvider),
          pictures: picturesFor(context, ref),
        );
        if (game != null) controller.load(game);
      case copyGame:
        await copyText(context, writePgn(ref.read(boardControllerProvider).game), l10n.gameCopied);
      case copyPosition:
        final position = ref.read(boardControllerProvider).game.position;
        await copyText(context, position.fen, l10n.positionCopied);
      case annotate:
        final annotation = await showNoteDialog(context, ref.read(boardControllerProvider).game);
        if (annotation != null) {
          controller.annotate(note: annotation.note, glyphs: annotation.glyphs);
        }
      case draw:
        final isDrawing = ref.read(boardControllerProvider).pen != null;
        controller.take(isDrawing ? null : CommentShapeColor.green);
      case findGames:
        ref.read(findGamesProvider)(ref.read(boardControllerProvider).game.position);
      case keepStudy:
        // A study keeps everything by itself.
        if (ref.read(boardStudyProvider) case final study?) {
          ref.read(openStudyPageProvider)(study.id);
          return;
        }
        final BoardState(:game, :orientation) = ref.read(boardControllerProvider);
        final ids = await ref.read(askToKeepProvider)([
          (name: _nameOf(game, ref, l10n), game: game.toStart(), side: orientation),
        ]);
        if (ids.isNotEmpty) controller.keepIn(ids.single);
      case solution:
        final game = ref.read(boardControllerProvider).game;
        final solved = await showSolutionDialog(context, game);
        // The user may have gone on in the meantime, but the dialog was in front of everything.
        if (solved != null) controller.extend(solved);
      case share:
        final BoardState(:game, :orientation) = ref.read(boardControllerProvider);
        await showShareDialog(context, game, orientation);
      case sheet:
        final game = ref.read(boardControllerProvider).game;
        ref.read(openSheetProvider)([
          // What comes next is the solution.
          (game: Game.from(game.current, tags: game.tags), title: null),
        ]);
      case makeMainLine:
        controller.makeMainLine();
      case delete:
        controller.delete();
      case typeMove:
        controller.showMoveField();
      case showKeys:
        final platform = Theme.of(context).platform;
        await showShortcuts(context, [
          for (final command in values)
            if (command.keysOn(platform).firstOrNull case final key? when command != showKeys)
              (label: command.label(l10n), keys: keyName(key, platform)),
        ]);
    }
  }
}

/// A button with the icon of a [BoardCommand]. It can be pressed if that would change anything.
class BoardCommandButton extends ConsumerWidget {
  const BoardCommandButton(this.command, {super.key});

  final BoardCommand command;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final onPressed = ref.watch(boardControllerProvider.select(command.isPossible))
        ? () => unawaited(command.run(context, ref))
        : null;
    if (command == BoardCommand.back || command == BoardCommand.forward) {
      return HoldButton(icon: command.icon!, label: command.tooltip(context), onPressed: onPressed);
    }
    return IconButton(
      onPressed: onPressed,
      tooltip: command.tooltip(context),
      icon: Icon(command.icon),
    );
  }
}

/// What a study of this [game] is called until the user says something else.
String _nameOf(Game game, WidgetRef ref, AppLocalizations l10n) =>
    game.tags.players ??
    game.tags.occasion(l10n) ??
    ref.read(openingBookProvider).value?.nameOf(game)?.name ??
    '';

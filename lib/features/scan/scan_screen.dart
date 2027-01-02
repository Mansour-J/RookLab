import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/game.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/features/scan/arrived_picture.dart';
import 'package:rooklab/features/scan/check_board.dart';
import 'package:rooklab/features/scan/choose_board.dart';
import 'package:rooklab/features/scan/flat_board.dart';
import 'package:rooklab/features/scan/mark_board.dart';
import 'package:rooklab/features/scan/position_actions.dart';
import 'package:rooklab/features/scan/scan_start.dart';
import 'package:rooklab/features/scan/scanned_board.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/studies/keep_studies.dart';

/// Finds the boards in a picture, lets the user correct one, and leads to what can be done with it.
class ScanScreen extends ConsumerStatefulWidget {
  const ScanScreen({super.key});

  @override
  ConsumerState<ScanScreen> createState() => _ScanScreenState();
}

/// What the page shows.
enum _Step { start, looking, choose, mark, check }

class _ScanScreenState extends ConsumerState<ScanScreen> {
  var _step = _Step.start;

  /// Where the page was before it began to look.
  var _before = _Step.start;

  /// More than one if there are several screens.
  List<ui.Image> _images = const [];

  /// All that were found in them, and those that the user has marked.
  List<ScannedBoard> _boards = const [];

  /// The one that is corrected.
  late ScannedBoard _board;

  /// The picture that it is in, or the one to begin with.
  late ui.Image _image;

  /// The ones to keep. Null while the user does not choose any.
  Set<ScannedBoard>? _chosen;

  /// Why there is no picture.
  String? _problem;
  final _startScroll = ScrollController();

  /// The boards that were counted, because a second button for one says nothing new.
  final _counted = <ScannedBoard>{};

  /// Goes up with each picture, so that a slow one does not take the place of a later one.
  int _turn = 0;

  /// Even a slow phone takes only a few seconds. Whatever takes longer than this has broken down.
  static const _longest = Duration(minutes: 1);

  @override
  void initState() {
    super.initState();
    ref.listenManual(arrivedPictureProvider, fireImmediately: true, (_, file) {
      if (file == null) return;
      // While widgets are built, nothing else can change.
      scheduleMicrotask(() {
        if (!mounted) return;
        ref.read(arrivedPictureProvider.notifier).clear();
        unawaited(_open(() async => file));
      });
    });
  }

  @override
  void dispose() {
    _startScroll.dispose();
    _forget();
    super.dispose();
  }

  void _forget() {
    for (final image in _images) {
      image.dispose();
    }
    _images = const [];
    _boards = const [];
    _chosen = null;
    _counted.clear();
  }

  /// The boards that there is something to do with, picture by picture. One that the user has marked takes the place of
  /// what was there before, as soon as there is something on it.
  List<ScannedBoard> get _known {
    final boards = [
      for (final board in _boards)
        if (!board.isMarked || !board.draft.isEmpty) board,
    ];
    return [
      for (final image in _images)
        for (final (index, board) in boards.indexed)
          if (board.image == image &&
              !boards.skip(index + 1).any((it) => it.isMarked && it.covers(board)))
            board,
    ];
  }

  /// Opens the file that [get] returns. Without one, the user has changed their mind, or [ifNone] says what is wrong.
  Future<void> _open(
    Future<Uint8List?> Function() get, {
    String? ifNone,
    String? ifImpossible,
  }) async {
    final l10n = AppLocalizations.of(context);
    final turn = ++_turn;
    final Uint8List? file;
    try {
      file = await get();
    } on Exception {
      if (_isOn(turn)) _fail(ifImpossible ?? l10n.scanNotAPicture);
      return;
    }
    if (!_isOn(turn)) return;
    if (file == null) {
      if (ifNone != null) _fail(ifNone);
      return;
    }
    await _look(turn, () async => [?await Picture.read(file!)], ifNone: l10n.scanNotAPicture);
  }

  Future<void> _takePhoto(Future<Uint8List?> Function() take) =>
      _open(take, ifImpossible: AppLocalizations.of(context).scanNoCamera);

  Future<void> _paste() => _open(
    ref.read(pictureChannelProvider).paste,
    ifNone: AppLocalizations.of(context).scanNothingToPaste,
  );

  Future<void> _scanScreen() async {
    final l10n = AppLocalizations.of(context);
    final turn = ++_turn;
    final List<Picture> screens;
    try {
      screens = await ref.read(pictureChannelProvider).captureScreens();
    } on Object catch (error, stackTrace) {
      _report(error, stackTrace, 'while taking a picture of the screen');
      if (_isOn(turn)) _fail(l10n.scanScreenFailed);
      return;
    }
    if (_isOn(turn)) await _look(turn, () async => screens, ifNone: l10n.scanScreenFailed);
  }

  /// Whether somebody still waits for what was begun in this [turn].
  bool _isOn(int turn) => mounted && turn == _turn;

  /// Says what the [problem] is. The boards that are there already stay.
  void _fail(String problem) {
    final hasPicture = _images.isNotEmpty;
    setState(() {
      if (_step == _Step.looking) _step = _before;
      _problem = hasPicture ? null : problem;
    });
    if (hasPicture) showMessage(context, problem);
    // The message is at the top, and the last way to get a picture can be further down.
    if (_startScroll.hasClients) _startScroll.jumpTo(0);
  }

  static void _report(Object error, StackTrace stackTrace, String context) =>
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stackTrace,
          library: 'RookLab',
          context: ErrorDescription(context),
        ),
      );

  void _wait() => setState(() {
    _before = _step == _Step.looking ? _before : _step;
    _step = _Step.looking;
    _problem = null;
  });

  /// Looks for boards in the pictures that [get] returns. If there are none, [ifNone] says what is wrong.
  Future<void> _look(
    int turn,
    Future<List<Picture>> Function() get, {
    required String ifNone,
  }) async {
    final l10n = AppLocalizations.of(context);
    final findBoards = ref.read(findBoardsProvider);
    final images = <ui.Image>[];
    final boards = <ScannedBoard>[];
    _wait();
    try {
      final pictures = await get();
      if (pictures.isEmpty && _isOn(turn)) return _fail(ifNone);
      for (final picture in pictures) {
        final image = await imageOf(picture);
        images.add(image);
        for (final found in await findBoards(picture).timeout(_longest)) {
          boards.add(ScannedBoard(image, found));
        }
      }
      if (_isOn(turn)) return _show(images, boards);
    } on Object catch (error, stackTrace) {
      _report(error, stackTrace, 'while looking for boards in a picture');
      if (_isOn(turn)) _fail(l10n.scanFailed);
    }
    for (final image in images) {
      image.dispose();
    }
  }

  void _show(List<ui.Image> images, List<ScannedBoard> boards) {
    _forget();
    ref.read(countProvider)(Event.pictureRead(boards: boards.length));
    setState(() {
      _problem = null;
      _images = images;
      _image = images.first;
      _boards = boards;
      _step = boards.isEmpty ? _Step.mark : _Step.choose;
    });
    if (boards case [final board]) _check(board);
  }

  void _check(ScannedBoard board) => setState(() {
    _board = board..isSeen = true;
    _image = board.image;
    _step = _Step.check;
  });

  /// A board that was set up by hand says nothing about how well RookLab reads pictures.
  void _countUse(ScannedBoard board, CorrectedBoard corrected) {
    if (board.found.board.occupied.isEmpty || !_counted.add(board)) return;
    ref.read(countProvider)(Event.positionUse(corrections: correctionsOf(board.found, corrected)));
  }

  /// Looks again at the part of an [image] that the user has marked.
  Future<void> _read(ui.Image image, List<Offset> corners) async {
    final turn = ++_turn;
    final findBoards = ref.read(findBoardsProvider);
    _wait();
    FoundBoard? board;
    try {
      final flat = await flatten(image, corners);
      board = (await findBoards(flat).timeout(_longest)).firstOrNull;
      if (board != null) {
        board = FoundBoard(
          corners: unflatten(board.corners, corners, flat.width),
          squares: board.squares,
          bottom: board.bottom,
          turn: board.turn,
        );
      }
    } on Object catch (error, stackTrace) {
      // The user can still set it up.
      _report(error, stackTrace, 'while reading a board that the user has marked');
    }
    if (_isOn(turn)) _add(image, board ?? _emptyAt(corners));
  }

  static FoundBoard _emptyAt(List<Offset> corners) => FoundBoard(
    corners: corners,
    squares: List.filled(64, (piece: null, certainty: 1, isMarked: false)),
  );

  void _add(ui.Image image, FoundBoard found) {
    final board = ScannedBoard(image, found, isMarked: true);
    _boards = [..._boards, board];
    _check(board);
  }

  void _chooseSeveral() {
    final l10n = AppLocalizations.of(context);
    setState(
      () => _chosen = {
        for (final board in _known)
          if (board.draft.check(l10n).board != null) board,
      },
    );
  }

  void _toggle(ScannedBoard board) => setState(() {
    final chosen = {...?_chosen};
    if (!chosen.remove(board)) chosen.add(board);
    _chosen = chosen;
  });

  Future<void> _keep() async {
    final l10n = AppLocalizations.of(context);
    final boards = [
      for (final board in _known)
        if (_chosen?.contains(board) ?? false)
          if (board.draft.check(l10n).board case final corrected?) (board, corrected),
    ];
    final isKept = await ref.read(keepStudiesProvider)([
      for (final (index, (_, (:position, :bottom))) in boards.indexed)
        (
          name: boards.length == 1 ? l10n.scanStudyName : l10n.scanStudyNumber(index + 1),
          game: Game(position),
          side: bottom,
        ),
    ]);
    if (!isKept || !mounted) return;
    for (final (board, corrected) in boards) {
      _countUse(board, corrected);
    }
    setState(() => _chosen = null);
    showMessage(context, l10n.studyKept(boards.length));
  }

  /// To the step before, or null if there is none.
  VoidCallback? get _back {
    final known = _known;
    void Function() to(_Step step) =>
        () => setState(() => _step = step);
    return switch (_step) {
      _Step.start => null,
      // Nobody waits for that any more.
      _Step.looking => () {
        _turn++;
        to(_before)();
      },
      _Step.choose when _chosen != null => () => setState(() => _chosen = null),
      _Step.check when known.length > 1 => to(_Step.choose),
      _Step.check when _board.isMarked => to(_Step.mark),
      _Step.mark when known.length > 1 => to(_Step.choose),
      _Step.mark when known.length == 1 && !known.single.isMarked => () => _check(known.single),
      _ => () => setState(() {
        _step = _Step.start;
        _forget();
      }),
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final back = _back;
    final chosen = _step == _Step.choose ? _chosen : null;
    final (title, body) = switch (_step) {
      _Step.start => (
        l10n.scanTitle,
        ScanStart(
          scroll: _startScroll,
          problem: _problem,
          onPhoto: _takePhoto,
          onFile: _open,
          onPaste: _paste,
          onScreen: _scanScreen,
        ),
      ),
      _Step.looking => (
        l10n.scanTitle,
        Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [const CircularProgressIndicator(), Text(l10n.scanLooking)],
            ),
          ),
        ),
      ),
      _Step.choose => (
        chosen == null ? l10n.scanChoose : l10n.studySelected(chosen.length),
        ChooseBoard(
          boards: _known,
          chosen: chosen,
          onTap: chosen == null ? _check : _toggle,
          onSeveral: _chooseSeveral,
          onMark: () => setState(() => _step = _Step.mark),
        ),
      ),
      _Step.mark => (
        l10n.scanBox,
        MarkBoard(
          images: _images,
          first: _image,
          foundNothing: _known.isEmpty,
          onMarked: _read,
          onByHand: (image, corners) => _add(image, _emptyAt(corners)),
        ),
      ),
      _Step.check => (
        l10n.scanCheck,
        CheckBoard(
          key: ObjectKey(_board),
          image: _image,
          corners: _board.found.corners,
          draft: _board.draft,
          onChanged: (draft) => setState(() => _board.draft = draft),
          actions: (corrected) =>
              PositionActions(corrected, onUsed: (corrected) => _countUse(_board, corrected)),
          others: [
            TextButton.icon(
              onPressed: () => setState(() => _step = _Step.mark),
              icon: const Icon(Icons.crop),
              label: Text(l10n.scanAnotherPart),
            ),
          ],
        ),
      ),
    };
    return PopScope(
      canPop: back == null,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) back?.call();
      },
      child: PageShortcuts(
        keys: [
          PageKey(
            [
              SingleActivator(
                LogicalKeyboardKey.keyV,
                control: defaultTargetPlatform != TargetPlatform.macOS,
                meta: defaultTargetPlatform == TargetPlatform.macOS,
                includeRepeats: false,
              ),
            ],
            l10n.scanPaste,
            _paste,
          ),
        ],
        child: PageFrame(
          width: _step == _Step.start ? PageWidth.choices : PageWidth.full,
          leading: chosen == null
              ? BackButton(onPressed: back ?? () => context.pop())
              : IconButton(onPressed: back, tooltip: l10n.cancel, icon: const Icon(Icons.close)),
          title: Text(title),
          body: SafeArea(child: body),
          bottom: chosen == null
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                    child: FilledButton.icon(
                      onPressed: chosen.isEmpty ? null : _keep,
                      icon: const Icon(Icons.bookmark_add_outlined),
                      label: Text(
                        chosen.length < 2 ? l10n.studyKeep : l10n.studyKeepMany(chosen.length),
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

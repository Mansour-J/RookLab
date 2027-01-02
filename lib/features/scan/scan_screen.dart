import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/page_keys.dart';
import 'package:rooklab/features/scan/arrived_picture.dart';
import 'package:rooklab/features/scan/check_board.dart';
import 'package:rooklab/features/scan/choose_board.dart';
import 'package:rooklab/features/scan/flat_board.dart';
import 'package:rooklab/features/scan/mark_board.dart';
import 'package:rooklab/features/scan/position_actions.dart';
import 'package:rooklab/features/scan/scan_start.dart';
import 'package:rooklab/features/scan/scanned_picture.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/notation/page_shortcuts.dart';
import 'package:rooklab/pictures/picture_channel.dart';
import 'package:rooklab/scanner/correct_board.dart';
import 'package:rooklab/scanner/find_boards.dart';
import 'package:rooklab/scanner/found_board.dart';
import 'package:rooklab/scanner/picture.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/statistics.dart';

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

  /// More than one if there are several screens.
  List<ScannedPicture> _pictures = const [];

  /// The one that is marked or corrected, and its board.
  late ScannedPicture _picture;
  late FoundBoard _board;

  /// Why there is no picture.
  String? _problem;

  /// The board that was counted last, because a second button for it says nothing new.
  FoundBoard? _counted;

  /// Goes up with each picture, so that a slow one does not take the place of a later one.
  int _turn = 0;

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
    _forget();
    super.dispose();
  }

  void _forget() {
    for (final (:image, boards: _) in _pictures) {
      image.dispose();
    }
    _pictures = const [];
  }

  int get _boardCount => _pictures.fold(0, (sum, it) => sum + it.boards.length);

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
      if (mounted && turn == _turn) _fail(ifImpossible ?? l10n.scanNotAPicture);
      return;
    }
    if (!mounted || turn != _turn) return;
    if (file == null) {
      if (ifNone != null) _fail(ifNone);
      return;
    }
    setState(() => _step = _Step.looking);
    final picture = await Picture.read(file);
    if (!mounted || turn != _turn) return;
    if (picture == null) return _fail(l10n.scanNotAPicture);
    await _look([picture], turn);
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
    final screens = await ref.read(pictureChannelProvider).captureScreens();
    if (!mounted || turn != _turn) return;
    if (screens.isEmpty) return _fail(l10n.scanScreenFailed);
    setState(() => _step = _Step.looking);
    await _look(screens, turn);
  }

  void _fail(String problem) => setState(() {
    _step = _Step.start;
    _problem = problem;
  });

  Future<void> _look(List<Picture> pictures, int turn) async {
    final findBoards = ref.read(findBoardsProvider);
    final scanned = <ScannedPicture>[
      for (final picture in pictures)
        (image: await imageOf(picture), boards: await findBoards(picture)),
    ];
    if (!mounted || turn != _turn) {
      for (final (:image, boards: _) in scanned) {
        image.dispose();
      }
      return;
    }
    _forget();
    ref.read(countProvider)(
      Event.pictureRead(boards: scanned.fold(0, (sum, it) => sum + it.boards.length)),
    );
    setState(() {
      _problem = null;
      _pictures = scanned;
      _picture = scanned.first;
      if (_boardCount == 1) {
        _picture = scanned.firstWhere((it) => it.boards.isNotEmpty);
        _board = _picture.boards.single;
        _step = _Step.check;
      } else {
        _step = _boardCount == 0 ? _Step.mark : _Step.choose;
      }
    });
  }

  void _check(ScannedPicture picture, FoundBoard board) => setState(() {
    _picture = picture;
    _board = board;
    _step = _Step.check;
  });

  /// A board that was set up by hand says nothing about how well RookLab reads pictures.
  void _countUse(CorrectedBoard corrected) {
    if (_board == _counted || _board.board.occupied.isEmpty) return;
    _counted = _board;
    ref.read(countProvider)(Event.positionUse(corrections: correctionsOf(_board, corrected)));
  }

  /// Looks again at the part of a picture that the user has marked.
  Future<void> _read(ScannedPicture picture, List<Offset> corners) async {
    final turn = ++_turn;
    final findBoards = ref.read(findBoardsProvider);
    setState(() => _step = _Step.looking);
    final flat = await flatten(picture.image, corners);
    final boards = await findBoards(flat);
    if (!mounted || turn != _turn) return;
    final board = boards.firstOrNull;
    _check(
      picture,
      board == null
          ? _emptyAt(corners)
          : FoundBoard(
              corners: unflatten(board.corners, corners, flat.width),
              squares: board.squares,
              bottom: board.bottom,
              turn: board.turn,
            ),
    );
  }

  static FoundBoard _emptyAt(List<Offset> corners) => FoundBoard(
    corners: corners,
    squares: List.filled(64, (piece: null, certainty: 1, isMarked: false)),
  );

  /// To the step before, or null if there is none.
  VoidCallback? get _back {
    final before = switch (_step) {
      _Step.start => null,
      _Step.check when _boardCount != 1 => _boardCount == 0 ? _Step.mark : _Step.choose,
      _Step.mark when _boardCount > 1 => _Step.choose,
      _Step.mark when _boardCount == 1 => _Step.check,
      _ => _Step.start,
    };
    if (before == null) return null;
    return () => setState(() {
      // Nobody waits for that any more.
      _turn++;
      _step = before;
      if (before == _Step.start) _forget();
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final back = _back;
    final (title, body) = switch (_step) {
      _Step.start => (
        l10n.scanTitle,
        ScanStart(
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
        l10n.scanChoose,
        ChooseBoard(
          pictures: _pictures,
          onChosen: _check,
          onMark: () => setState(() => _step = _Step.mark),
        ),
      ),
      _Step.mark => (
        l10n.scanBox,
        MarkBoard(
          pictures: _pictures,
          first: _picture,
          foundNothing: _boardCount == 0,
          onMarked: _read,
          onByHand: (picture, corners) => _check(picture, _emptyAt(corners)),
        ),
      ),
      _Step.check => (
        l10n.scanCheck,
        CheckBoard(
          key: ObjectKey(_board),
          image: _picture.image,
          found: _board,
          actions: (board) => PositionActions(board, onUsed: _countUse),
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
          leading: BackButton(onPressed: back ?? () => context.pop()),
          title: Text(title),
          body: SafeArea(child: body),
        ),
      ),
    );
  }
}

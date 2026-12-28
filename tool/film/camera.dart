import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dartchess/dartchess.dart' show Move, NormalMove;
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../test/support/app.dart';
import 'crew.dart';

/// Films the app: sixty pictures for each second of the app's own time, however long they take to make.
///
/// A take is a folder in build/film/takes. It has each picture once, and a `take.json` that says which one is
/// shown when, where somebody tapped, which sounds the app played, and where the [mark]s are.
class Camera {
  Camera(this._tester, this._name) {
    SchedulerBinding.instance.addPersistentFrameCallback((_) => _hasChanged = true);
  }

  static const rate = 60;
  static const _frame = Duration(microseconds: 1000000 ~/ rate);

  late final engineer = Engineer(_tester);

  final WidgetTester _tester;
  final String _name;

  /// Empty when the filming begins.
  late final Directory _folder = () {
    final folder = Directory('build/film/takes/$_name');
    if (folder.existsSync()) folder.deleteSync(recursive: true);
    return folder..createSync(recursive: true);
  }();

  /// The number of each picture by what is on it.
  final _pictures = <int, int>{};

  /// Which picture is shown at each moment.
  final _frames = <int>[];
  final _taps = <Map<String, num>>[];
  final _sounds = <Map<String, Object>>[];
  final _marks = <String, int>{};
  bool _hasChanged = true;

  /// Films for this many [seconds].
  Future<void> roll(double seconds) async {
    for (var left = (seconds * rate).round(); left > 0; left--) {
      await _live();
      _listen();
      await _shoot();
    }
  }

  /// Lets this many [seconds] go by without filming.
  Future<void> wait(double seconds) async {
    for (var left = (seconds * rate).round(); left > 0; left--) {
      await _live();
    }
    sounds.takePlayed();
  }

  Future<void> _live() async {
    filmTime = filmTime.add(_frame);
    await engineer.work(1 / rate);
    await _tester.pump(_frame);
  }

  /// Films until nothing moves any more, but no longer than [most] seconds.
  Future<void> settle({double most = 3}) async {
    for (var left = (most * rate).round(); left > 0 && _tester.binding.hasScheduledFrame; left--) {
      await roll(1 / rate);
    }
  }

  /// Remembers this moment, so that the film can be cut to it.
  void mark(String name) => _marks[name] = _frames.length;

  /// Taps in the middle of what [target] finds, or at an [Offset], with a finger that stays for a moment.
  Future<void> tap(Object target) async {
    final place = target is Offset ? target : _tester.getCenter(target as FinderBase<Element>);
    _taps.add({'frame': _frames.length, 'x': place.dx, 'y': place.dy});
    final finger = await _tester.startGesture(place);
    await roll(0.07);
    await finger.up();
    await roll(1 / rate);
  }

  /// Moves a finger along [places], in a way that looks like a hand.
  Future<void> drag(List<Offset> places, {double seconds = 0.6}) async {
    final finger = await _tester.startGesture(places.first);
    final start = _frames.length;
    final count = (seconds * rate).round();
    for (var step = 1; step <= count; step++) {
      final along = Curve.ease(step / count) * (places.length - 1);
      final index = along.floor().clamp(0, places.length - 2);
      final place = Offset.lerp(places[index], places[index + 1], along - index)!;
      await finger.moveTo(place);
      _taps.add({
        'frame': _frames.length,
        'x': place.dx,
        'y': place.dy,
        'drag': _frames.length - start,
      });
      await roll(1 / rate);
    }
    await finger.up();
    await roll(1 / rate);
  }

  /// Types [text] into the field that has the focus.
  Future<void> type(String text, {double pause = 0.075}) async {
    for (var length = 1; length <= text.length; length++) {
      _tester.testTextInput.enterText(text.substring(0, length));
      await roll(pause);
    }
  }

  /// Plays a move on the board with two taps, and films the piece on its way.
  Future<void> move(Move move, {double pause = 0.12}) async {
    if (move case NormalMove(:final from, :final to)) {
      await tap(_tester.centerOf(from));
      await roll(pause);
      await tap(_tester.centerOf(to));
    }
  }

  /// Lets a piece be dragged instead.
  Future<void> dragPiece(NormalMove move, {double seconds = 0.45}) =>
      drag([_tester.centerOf(move.from), _tester.centerOf(move.to)], seconds: seconds);

  void _listen() {
    for (final sound in sounds.takePlayed()) {
      _sounds.add({'frame': _frames.length, 'sound': sound});
    }
  }

  Future<void> _shoot() async {
    if (!_hasChanged) {
      _frames.add(_frames.last);
      return;
    }
    _hasChanged = false;
    await _tester.runAsync(() async {
      final screen = _tester.binding.renderViews.single;
      final picture = await (screen.debugLayer! as OffsetLayer).toImage(screen.paintBounds);
      final pixels = await picture.toByteData();
      final look = _lookOf(pixels!);
      if (_pictures[look] case final known?) {
        _frames.add(known);
      } else {
        final number = _pictures[look] = _pictures.length;
        _frames.add(number);
        final png = await picture.toByteData(format: ui.ImageByteFormat.png);
        File('${_folder.path}/$number.png').writeAsBytesSync(png!.buffer.asUint8List());
      }
      picture.dispose();
    });
  }

  /// A number that says what is on a picture (FNV-1a).
  static int _lookOf(ByteData pixels) {
    var hash = 0x4bf29ce484222325;
    for (final word in Uint64List.sublistView(pixels)) {
      hash = (hash ^ word) * 0x100000001b3;
    }
    return hash;
  }

  /// Takes a single picture, for the page with the screenshots: build/film/pictures.
  Future<void> photograph([String? name]) => _tester.runAsync(() async {
    final screen = _tester.binding.renderViews.single;
    final picture = await (screen.debugLayer! as OffsetLayer).toImage(screen.paintBounds);
    final png = await picture.toByteData(format: ui.ImageByteFormat.png);
    picture.dispose();
    File('build/film/pictures/${name ?? _name}.png')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(png!.buffer.asUint8List());
  });

  /// Ends the take.
  void cut() {
    final size = _tester.view.physicalSize;
    File('${_folder.path}/take.json').writeAsStringSync(
      jsonEncode({
        'name': _name,
        'rate': rate,
        'width': size.width,
        'height': size.height,
        'scale': _tester.view.devicePixelRatio,
        'pictures': _pictures.length,
        'frames': _frames,
        'taps': _taps,
        'sounds': _sounds,
        'marks': _marks,
      }),
    );
  }
}

/// Begins and ends slowly.
abstract final class Curve {
  static double ease(double t) =>
      t < 0.5 ? 4 * t * t * t : 1 - (-2 * t + 2) * (-2 * t + 2) * (-2 * t + 2) / 2;
}

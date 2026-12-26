// Makes the sound set "wood" out of nothing but arithmetic, so that it is RookLab's own and free.
//
//   dart tool/make_sounds.dart [folder]
//
// Needs ffmpeg. Without a folder it replaces the sounds of the app.
//
// Something made of wood has a few tones that fade within moments, the high ones first. How fast they
// fade makes the difference between a piece on a board and the bar of a marimba.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

const _rate = 44100;

/// The tones of a piece that is put on a board: hertz, loudness, and seconds until it has faded to a
/// third.
const _board = [
  (155.0, 0.95, 0.036),
  (300.0, 1.00, 0.026),
  (590.0, 0.42, 0.015),
  (1130.0, 0.14, 0.008),
  (1980.0, 0.04, 0.005),
];

/// What the tones of a marimba's bar are, compared to the lowest one.
const _bar = [(1.0, 1.0, 0.18), (3.93, 0.14, 0.040), (9.4, 0.03, 0.010)];

void main(List<String> arguments) {
  final folder = arguments.firstOrNull ?? 'assets/sounds/wood';
  Directory(folder).createSync(recursive: true);
  // Notes that belong together: C, E, G and C again.
  const c = 261.63, e = 329.63, g = 392.0, highC = 523.25;
  final sounds = {
    'move': _Sound(0.24)..knock(at: 0, pitch: 1, loudness: 1),
    // Piece against piece, and then onto the board.
    'capture': _Sound(0.3)
      ..knock(at: 0, pitch: 1.5, loudness: 0.6)
      ..knock(at: 0.05, pitch: 0.88, loudness: 1),
    'check': _Sound(0.45)..note(at: 0.06, hertz: highC, loudness: 0.6),
    'genericNotify': _Sound(0.7)
      ..note(at: 0, hertz: e, loudness: 0.8)
      ..note(at: 0.11, hertz: g, loudness: 0.8),
    'lowTime': _Sound(0.45)
      ..knock(at: 0, pitch: 1.9, loudness: 0.9)
      ..knock(at: 0.13, pitch: 1.9, loudness: 0.9)
      ..knock(at: 0.26, pitch: 1.9, loudness: 0.9),
    'victory': _Sound(1.1)
      ..note(at: 0, hertz: c, loudness: 0.7)
      ..note(at: 0.1, hertz: e, loudness: 0.7)
      ..note(at: 0.2, hertz: g, loudness: 0.7)
      ..note(at: 0.32, hertz: highC, loudness: 0.9),
    'defeat': _Sound(1.1)
      ..note(at: 0, hertz: g, loudness: 0.7)
      ..note(at: 0.16, hertz: e, loudness: 0.7)
      ..note(at: 0.34, hertz: c / 2, loudness: 0.9),
    'draw': _Sound(0.9)
      ..note(at: 0, hertz: e, loudness: 0.8)
      ..note(at: 0.2, hertz: e, loudness: 0.8),
  };
  for (final MapEntry(key: name, value: sound) in sounds.entries) {
    sound.write('$folder/$name.mp3', peak: name == 'move' || name == 'capture' ? 0.6 : 0.4);
  }
}

class _Sound {
  _Sound(double seconds) : _samples = Float64List((seconds * _rate).round());

  final Float64List _samples;

  /// Always the same noise, so that the files only change if this program does.
  final _random = Random(64);

  void knock({required double at, required double pitch, required double loudness}) {
    for (final (hertz, part, fade) in _board) {
      _tone(at, hertz * pitch, part * loudness, fade / pitch);
    }
    // The moment of the hit itself.
    final start = (at * _rate).round();
    var last = 0.0;
    for (var i = 0; i < _rate ~/ 100 && start + i < _samples.length; i++) {
      last += 0.12 * (_random.nextDouble() * 2 - 1 - last);
      _samples[start + i] += last * 0.9 * loudness * exp(-i / _rate / 0.0018);
    }
  }

  void note({required double at, required double hertz, required double loudness}) {
    for (final (times, part, fade) in _bar) {
      _tone(at, hertz * times, part * loudness, fade);
    }
  }

  void _tone(double at, double hertz, double loudness, double fade) {
    final start = (at * _rate).round();
    for (var i = 0; start + i < _samples.length; i++) {
      final time = i / _rate;
      // Without the first factor it would begin with a click.
      _samples[start + i] +=
          (1 - exp(-time / 0.0011)) * loudness * exp(-time / fade) * sin(2 * pi * hertz * time);
    }
  }

  void write(String path, {required double peak}) {
    final loudest = _samples.fold(0.0, (most, sample) => max(most, sample.abs()));
    final silence = _rate ~/ 100;
    final data = Int16List(_samples.length);
    for (final (i, sample) in _samples.indexed) {
      final end = min(1, (_samples.length - i) / silence);
      data[i] = (sample / loudest * peak * end * 32767).round();
    }
    final raw = File('$path.raw')..writeAsBytesSync(data.buffer.asUint8List());
    final result = Process.runSync('ffmpeg', [
      ...['-y', '-loglevel', 'error', '-f', 's16le', '-ar', '$_rate', '-ac', '1', '-i', raw.path],
      ...['-map_metadata', '-1', '-c:a', 'libmp3lame', '-b:a', '96k', path],
    ]);
    raw.deleteSync();
    if (result.exitCode != 0) throw StateError('${result.stderr}');
  }
}

import 'package:clock/clock.dart';

/// Something that went wrong in the app itself, in the form that PostHog has for errors. It then shows where that was
/// in the code, and puts the same errors together.
///
/// Whoever makes one must not pass on the text of an error, because there can be a name, a file or a game in it. So
/// [type] is the name of a class, [reason] has only words and numbers that come from the code, and each of the
/// [frames] is a place in the code. `ErrorLog` takes care of it. **That must stay so.**
final class ErrorReport {
  ErrorReport({
    required this.type,
    this.reason = '',
    List<Frame> frames = const [],
    this.isHandled = true,
    this.isCrash = false,
    DateTime? time,
  }) : frames = List.unmodifiable(frames.take(maxFrames)),
       time = time ?? clock.now();

  /// An error that calls itself has thousands. The place where it happened is at the beginning.
  static const maxFrames = 50;

  final String type;
  final String reason;

  /// Where it happened first, and then what had called that.
  final List<Frame> frames;

  /// Whether the app knew what to do about it.
  final bool isHandled;

  /// Whether the app has ended because of it.
  final bool isCrash;

  final DateTime time;

  /// The same for errors that say nothing new.
  String get key => frames.isEmpty ? '$type $reason' : '$type ${frames.take(5).join(' ')}';

  Map<String, Object?> toJson() => {
    r'$exception_list': [
      {
        'type': type,
        'value': reason,
        'mechanism': {'type': 'generic', 'handled': isHandled, 'synthetic': false},
        if (frames.isNotEmpty)
          'stacktrace': {
            'type': 'raw',
            // PostHog wants the place where it happened at the end.
            'frames': [for (final frame in frames.reversed) frame.toJson()],
          },
      },
    ],
    r'$exception_level': isCrash ? 'fatal' : 'error',
  };
}

/// A place in the code.
final class Frame {
  const Frame({
    required this.language,
    required this.function,
    this.file,
    this.line,
    this.isOurs = false,
  });

  final String language;
  final String function;

  /// Without the folder that it was in on the computer that built the app, or that it is in on this device.
  final String? file;
  final int? line;

  /// Whether it is in our own code. PostHog shows these first.
  final bool isOurs;

  /// Reads what Dart says about an error. Lines that it cannot read are left out.
  static List<Frame> readAll(StackTrace stackTrace) => [
    for (final line in '$stackTrace'.split('\n'))
      if (_dartLine.firstMatch(line.trimRight()) case final match?)
        _ofDart(match[1]!, match[2]!, int.tryParse(match[3] ?? '')),
  ];

  /// Such as `#1      _BoardState.build.<anonymous closure> (package:rooklab/features/board/board.dart:12:5)`. There
  /// is no column in a release.
  static final _dartLine = RegExp(r'^#\d+\s+(.+) \((.+?)(?::(\d+))?(?::\d+)?\)$');

  static Frame _ofDart(String function, String place, int? line) {
    const ours = 'package:rooklab/';
    final isOurs = place.startsWith(ours);
    return Frame(
      language: 'dart',
      function: function,
      file: isOurs
          ? 'lib/${place.substring(ours.length)}'
          : place.startsWith('package:') || place.startsWith('dart:')
          ? place
          // Only the name, because the folders can have that of the user.
          : baseName(place),
      line: line,
      isOurs: isOurs,
    );
  }

  /// What is left of a [path] without its folders, whatever system it is from.
  static String baseName(String path) => path.split(RegExp(r'[/\\!]')).last;

  /// PostHog looks nothing up for a `custom` frame, because nothing is missing in ours.
  Map<String, Object?> toJson() => {
    'platform': 'custom',
    'lang': language,
    'function': function,
    'filename': ?file,
    'lineno': ?line,
    'in_app': isOurs,
    'resolved': true,
  };

  @override
  String toString() => '$function (${file ?? '?'}${line == null ? '' : ':$line'})';
}

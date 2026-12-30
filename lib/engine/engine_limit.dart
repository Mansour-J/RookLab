/// When the engine stops thinking about a position by itself. Whatever is reached first ends it.
final class EngineLimit {
  const EngineLimit({this.depth, this.time, this.nodes});

  /// The engine goes on until it is told to stop.
  static const none = EngineLimit();

  /// How many half-moves to look ahead.
  final int? depth;

  final Duration? time;

  /// How many positions to look at.
  final int? nodes;

  static final _written = RegExp(
    r'^(?:depth ([1-9]\d*))? ?(?:movetime ([1-9]\d*))? ?(?:nodes ([1-9]\d*))?$',
  );

  /// Understands what [write] writes, unless that is nothing. Throws a [FormatException] for anything else.
  factory EngineLimit.read(String text) {
    final match = _written.firstMatch(text);
    int? number(int group) => switch (match?[group]) {
      final digits? => int.parse(digits),
      null => null,
    };
    final limit = EngineLimit(
      depth: number(1),
      time: match?[2] == null ? null : Duration(milliseconds: number(2)!),
      nodes: number(3),
    );
    return limit == none ? throw FormatException('Not a limit', text) : limit;
  }

  /// In the words of UCI, such as `depth 20 movetime 5000`. Empty if there is none.
  String write() => [
    if (depth case final depth?) 'depth $depth',
    if (time case final time?) 'movetime ${time.inMilliseconds}',
    if (nodes case final nodes?) 'nodes $nodes',
  ].join(' ');

  /// The same, but with no more than [time] for a position.
  EngineLimit within(Duration time) => EngineLimit(
    depth: depth,
    time: switch (this.time) {
      final own? when own < time => own,
      _ => time,
    },
    nodes: nodes,
  );

  /// Whether the engine looks at least as far with this limit as with the [other].
  bool covers(EngineLimit other) {
    bool isEnough(num? own, num? others) => own == null || others != null && own >= others;
    return isEnough(depth, other.depth) &&
        isEnough(time?.inMilliseconds, other.time?.inMilliseconds) &&
        isEnough(nodes, other.nodes);
  }

  @override
  bool operator ==(Object other) =>
      other is EngineLimit && other.depth == depth && other.time == time && other.nodes == nodes;

  @override
  int get hashCode => Object.hash(depth, time, nodes);

  @override
  String toString() => 'EngineLimit(${write()})';
}

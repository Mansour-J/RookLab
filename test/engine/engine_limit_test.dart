import 'package:flutter_test/flutter_test.dart';
import 'package:rooklab/engine/engine_limit.dart';

void main() {
  const depth = EngineLimit(depth: 16);
  const time = EngineLimit(time: Duration(milliseconds: 500));
  const nodes = EngineLimit(nodes: 1000000);
  const all = EngineLimit(depth: 20, time: Duration(seconds: 5), nodes: 1000000);

  test('is written in the words of the engine, and understood again', () {
    expect([depth, time, nodes, all].map((limit) => limit.write()), [
      'depth 16',
      'movetime 500',
      'nodes 1000000',
      'depth 20 movetime 5000 nodes 1000000',
    ]);
    for (final limit in [depth, time, nodes, all]) {
      expect(EngineLimit.read(limit.write()), limit);
    }
    expect(EngineLimit.none.write(), isEmpty);
    expect('$all', contains('movetime 5000'));
  });

  test('is not understood if it is anything else', () {
    for (final text in [
      '',
      ' ',
      'depth',
      'depth 0',
      'depth -3',
      'depth 3.5',
      'depth 16 depth 18',
      'nodes 5 depth 16',
      'infinite',
      'depth 16\nquit',
    ]) {
      expect(() => EngineLimit.read(text), throwsFormatException, reason: text);
    }
  });

  test('can be shortened, but not made longer', () {
    const five = Duration(seconds: 5);
    expect(depth.within(five), const EngineLimit(depth: 16, time: five));
    expect(time.within(five), time);
    expect(const EngineLimit(time: Duration(minutes: 1)).within(five).time, five);
    expect(EngineLimit.none.within(five), const EngineLimit(time: five));
  });

  test('knows which of two looks at least as far', () {
    expect(depth.covers(depth), isTrue);
    expect(depth.covers(const EngineLimit(depth: 14)), isTrue);
    expect(depth.covers(const EngineLimit(depth: 18)), isFalse);
    // What is reached first ends it, so one more limit can only make it shorter.
    expect(depth.covers(all), isFalse);
    expect(const EngineLimit(depth: 20).covers(all), isTrue);
    expect(all.covers(const EngineLimit(depth: 20)), isFalse);
    // Nobody knows which of these is further.
    expect(depth.covers(nodes), isFalse);
    expect(nodes.covers(time), isFalse);
    expect(EngineLimit.none.covers(all), isTrue);
    expect(all.covers(EngineLimit.none), isFalse);
  });

  test('is the same if it ends at the same point', () {
    expect({depth, EngineLimit.read('depth 16'), time, nodes, all}, hasLength(4));
  });
}

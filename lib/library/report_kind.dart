import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/setting.dart';

/// How thoroughly the engine looks at a game.
enum ReportKind {
  quick,
  deep;

  /// When the engine is done with a position of the game.
  SettingProvider<EngineLimit> get limitProvider => switch (this) {
    quick => _quickLimitProvider,
    deep => _deepLimitProvider,
  };
}

/// The kind of report that somebody gets who asks for one.
final reportKindProvider = SettingProvider<ReportKind>(
  () => _ReportSetting(
    PreferenceKey.reportKind,
    choices: ReportKind.values.asNameMap(),
    fallback: ReportKind.quick,
    earlier: const {'20': ReportKind.deep},
  ),
);

final _quickLimitProvider = SettingProvider<EngineLimit>(
  () => _ReportSetting(
    PreferenceKey.quickLimit,
    choices: _limits,
    fallback: LimitKind.depth.usualFor(ReportKind.quick),
    earlier: const {'12': EngineLimit(depth: 12)},
  ),
);

final _deepLimitProvider = SettingProvider<EngineLimit>(
  () => Setting(
    PreferenceKey.deepLimit,
    choices: _limits,
    fallback: LimitKind.depth.usualFor(ReportKind.deep),
  ),
);

/// Begins with what the user chose up to version 1.9.0, when there was one kind of report with a depth of
/// 12, 16 or 20.
class _ReportSetting<T> extends Setting<T> {
  _ReportSetting(
    super.key, {
    required super.choices,
    required super.fallback,
    required this._earlier,
  });

  final Map<String, T> _earlier;

  @override
  T get fallback {
    final depth = ref.read(preferencesProvider).get(PreferenceKey.gameDepth.storageKey);
    return _earlier[depth] ?? super.fallback;
  }
}

/// What it is that ends the search for a position of a game.
enum LimitKind {
  depth,
  time,
  nodes;

  static LimitKind of(EngineLimit limit) => switch (limit) {
    EngineLimit(time: _?) => time,
    EngineLimit(nodes: _?) => nodes,
    _ => depth,
  };

  /// What the user can choose from.
  List<EngineLimit> get choices => switch (this) {
    depth => [for (var depth = 10; depth <= 30; depth += 2) EngineLimit(depth: depth)],
    time => [
      for (final time in const [200, 500, 1000, 2000, 3000, 5000, 10000, 20000, 30000, 60000])
        EngineLimit(time: Duration(milliseconds: time)),
    ],
    nodes => [for (final nodes in nodeCounts) EngineLimit(nodes: nodes)],
  };

  /// The one that most people would want.
  EngineLimit usualFor(ReportKind kind) => switch ((this, kind)) {
    (depth, ReportKind.quick) => const EngineLimit(depth: 16),
    (depth, ReportKind.deep) => const EngineLimit(depth: 20),
    (time, ReportKind.quick) => const EngineLimit(time: Duration(milliseconds: 500)),
    (time, ReportKind.deep) => const EngineLimit(time: Duration(seconds: 5)),
    (nodes, ReportKind.quick) => const EngineLimit(nodes: 500000),
    (nodes, ReportKind.deep) => const EngineLimit(nodes: 5000000),
  };
}

final _limits = {
  for (final kind in LimitKind.values)
    for (final limit in kind.choices) limit.write(): limit,
};

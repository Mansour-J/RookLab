import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/l10n/app_localizations.dart';

extension LimitWords on EngineLimit {
  /// Such as `Depth 20`, or `Depth 20, at most 5 seconds for each position`.
  String inWords(AppLocalizations l10n) {
    final seconds = time == null ? null : time!.inMilliseconds / 1000;
    final isOnlyTime = depth == null && nodes == null;
    return [
      if (depth case final depth?) l10n.depthNumber(depth),
      if (nodes case final nodes?) l10n.nodeCount(nodes),
      if (seconds != null)
        isOnlyTime ? l10n.secondsPerPosition(seconds) : l10n.atMostPerPosition(seconds),
    ].join(', ');
  }
}

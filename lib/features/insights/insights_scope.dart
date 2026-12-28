import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/insights/topic.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/online/players.dart';

/// Tells the widgets below it whose games they are about, and where the pages are that they lead to.
class InsightsScope extends InheritedWidget {
  const InsightsScope({super.key, required this.group, required this.path, required super.child});

  final GameGroup group;

  /// Where the pages of the topics are.
  final String path;

  static InsightsScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<InsightsScope>()!;

  /// The page with the games that a topic is about.
  String locationOf(Topic topic) => '$path/${topic.id}';

  @override
  bool updateShouldNotify(InsightsScope old) => old.group != group || old.path != path;
}

/// Why games are no longer being analysed, if they should be.
String? analysisProblemIn(AppLocalizations l10n, WidgetRef ref) {
  if (ref.watch(gameAnalyserProvider.select((it) => it.failed)) == null) return null;
  return ref.watch(isReadyProvider(Download.stockfish)) ? l10n.analysisFailed : l10n.needsStockfish;
}

extension GroupInWords on GameGroup {
  /// The name of the player if that is not the user. The texts say "you" to whoever played.
  String? strangerIn(WidgetRef ref) => switch (this) {
    GamesOfPlayer(:final site, :final name) => switch (ref
        .watch(playersProvider)
        .find(site, name)) {
      final row? when row.isUser => null,
      final row => row?.name ?? name,
    },
    _ => null,
  };

  String titleIn(AppLocalizations l10n, WidgetRef ref) => switch (strangerIn(ref)) {
    null => l10n.insightsTitle,
    final name => l10n.insightsTitleOf(name),
  };
}

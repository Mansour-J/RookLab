import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/line_chart.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/played_games.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/rating_history.dart';

/// How the ratings of a player changed over time, for each account and each speed.
class RatingsScreen extends ConsumerWidget {
  const RatingsScreen(this.group, {super.key, required this.parent});

  final GameGroup group;

  /// Where going back leads.
  final String parent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final name = ref.watch(groupNameProvider(group));
    final accounts = ref.watch(accountsProvider(group));
    final inGames = ref.watch(ratingsInGamesProvider(group));
    final hasOthers = accounts.length > 1;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          onPressed: () => context.go(parent),
          tooltip: l10n.back,
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(name == null ? l10n.yourRatings : l10n.ratingsOf(name)),
      ),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: [
              if (accounts.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(l10n.ratingsNeedAccount),
                ),
              for (final account in accounts)
                _Account(
                  account,
                  showsName: hasOthers,
                  inGames: [
                    for (final line in inGames)
                      if (line.account == account) line,
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Account extends ConsumerWidget {
  const _Account(this.account, {required this.showsName, required this.inGames});

  final GamesOfPlayer account;
  final bool showsName;
  final List<RatingLine> inGames;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final GamesOfPlayer(:site, :name) = account;
    final history = site == GameSite.lichess
        ? ref.watch(lichessRatingsProvider(name.toLowerCase()))
        : null;
    final all = history?.value;
    final lines = all != null && all.isNotEmpty
        ? [
            for (final MapEntry(key: speed, value: points) in all.entries)
              (account: account, speed: speed, points: points),
          ]
        : inGames;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showsName)
          Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Semantics(
              header: true,
              child: Text('$name · ${site.title}', style: theme.textTheme.titleLarge),
            ),
          ),
        if (history?.isLoading ?? false)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(l10n.loadingGames(site.title), style: faint),
          ),
        if (history?.hasError ?? false)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Notice.warning(l10n.ratingsNotLoaded(site.title)),
          ),
        if (lines.isEmpty)
          Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Text(l10n.noRatings))
        else if (all == null || all.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(l10n.ratingsFromGames, style: faint),
          ),
        for (final (:speed, :points, account: _) in lines) _Line(speed.label(l10n), points: points),
      ],
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.title, {required this.points});

  final String title;
  final List<RatingPoint> points;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final RatingPoint(day: first) = points.first;
    final (day: last, rating: now) = points.last;
    final best = points.map((it) => it.rating).reduce(math.max);
    final date = DateFormat('yyyy-MM-dd');
    final time = last.difference(first).inDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        MergeSemantics(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
              Text('$now', style: theme.textTheme.titleLarge),
            ],
          ),
        ),
        Text(l10n.bestRating(best), style: faint),
        if (time > 0) ...[
          const SizedBox(height: 8),
          LineChart(
            [for (final point in points) point.rating.toDouble()],
            at: [for (final point in points) point.day.difference(first).inDays / time],
            description: l10n.ratingsChart(title, points.first.rating, now),
            minRange: 100,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(child: Text(date.format(first), style: faint)),
              Text(date.format(last), style: faint),
            ],
          ),
        ] else
          Text(date.format(first), style: faint),
      ],
    );
  }
}

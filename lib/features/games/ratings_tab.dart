import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/line_chart.dart';
import 'package:rooklab/design/notice.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/features/games/player_entries.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/library/game_group.dart';
import 'package:rooklab/library/played_games.dart';
import 'package:rooklab/notation/date_words.dart';
import 'package:rooklab/notation/game_speed_words.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/online/rating_history.dart';
import 'package:rooklab/training/training.dart' show clockProvider;

/// How the ratings of a player changed over time, for each account and each speed.
class RatingsTab extends ConsumerWidget {
  const RatingsTab(this.group, {super.key});

  final GameGroup group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final accounts = ref.watch(accountsProvider(group));
    final inGames = ref.watch(knownRatingsProvider(group));
    return ListView(
      key: const PageStorageKey('ratings'),
      // The cards have the rest of the margin around them.
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 24),
      children: [
        for (final account in accounts)
          _Account(
            account,
            showsName: accounts.length > 1,
            inGames: [
              for (final line in inGames)
                if (line.account == account) line,
            ],
          ),
      ],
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
            padding: const EdgeInsets.fromLTRB(6, 24, 6, 0),
            child: Semantics(
              header: true,
              child: Text('$name · ${site.title}', style: theme.textTheme.titleLarge),
            ),
          ),
        if (history?.isLoading ?? false)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 0),
            child: Text(l10n.loadingGames(site.title), style: faint),
          ),
        if (history?.hasError ?? false)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 0),
            child: Notice.warning(l10n.ratingsNotLoaded(site.title)),
          ),
        if (lines.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 24),
            child: Text(l10n.noRatings),
          )
        else if (all == null || all.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(6, 16, 6, 0),
            child: Text(l10n.ratingsFromGames, style: faint),
          ),
        InColumns(
          minWidth: 360,
          max: 2,
          children: [
            for (final (:speed, :points, account: _) in lines)
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 12, 6, 0),
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _Line(speed.label(l10n), points: points),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

class _Line extends ConsumerWidget {
  const _Line(this.title, {required this.points});

  final String title;
  final List<RatingPoint> points;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final RatingPoint(day: first) = points.first;
    final (day: last, rating: now) = points.last;
    final best = points.map((it) => it.rating).reduce(math.max);
    final today = ref.read(clockProvider)();
    String inWords(DateTime day) => day.inWords(l10n, now: today);
    final time = last.difference(first).inDays;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
              Expanded(child: Text(inWords(first), style: faint)),
              Text(inWords(last), style: faint),
            ],
          ),
        ] else
          Text(inWords(first), style: faint),
      ],
    );
  }
}

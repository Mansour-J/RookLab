import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Chess, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/page_frame.dart';
import 'package:rooklab/design/two_columns.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_prompt.dart';
import 'package:rooklab/engine/piece_count.dart';
import 'package:rooklab/features/play/bot_picker.dart';
import 'package:rooklab/features/play/bot_words.dart';
import 'package:rooklab/features/play/clock_picker.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/help_switches.dart';
import 'package:rooklab/features/play/pairing_bar.dart';
import 'package:rooklab/features/play/pasted_start.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_options.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/features/play/record_tile.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/setting.dart';

/// Lets the user choose an opponent, a side and a clock.
class PlaySetup extends ConsumerWidget {
  const PlaySetup({super.key});

  /// What each half of the choices needs. A phone held sideways has room for both.
  static const _minColumn = 360.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final opponent = ref.watch(chosenOpponentProvider);
    final from = ref.watch(playStartProvider);

    Future<void> start() async {
      final hasHelp = !ref.read(withoutHelpProvider);
      // Before the game, so that no clock runs while it is downloaded.
      final isReady = await askForDownloads(context, ref, {
        ?opponent.download,
        if (hasHelp && ref.read(helpProvider).needsEngine) Download.stockfish,
      });
      if (!isReady || !context.mounted) return;
      ref
          .read(playProvider.notifier)
          .start(
            GameSetup(
              opponent: opponent,
              side: from?.side ?? ref.read(sideChoiceProvider).choose(math.Random()),
              timeControl: ref.read(timeControlProvider),
              hasHelp: hasHelp,
            ),
            userName: l10n.you,
            from:
                from?.position ??
                (opponent is StockfishOpponent && ref.read(startKindProvider) == StartKind.chess960
                    ? Chess960.start(math.Random().nextInt(Chess960.count))
                    : Chess.initial),
          );
      ref.read(playStartProvider.notifier).clear();
    }

    return LayoutBuilder(
      builder: (context, constraints) => PageFrame(
        width: columnsIn(context, constraints.maxWidth, minWidth: _minColumn) > 1
            ? PageWidth.full
            : PageWidth.choices,
        title: Text(from == null ? l10n.destinationPlay : l10n.playFromPosition),
        actions: [
          if (from != null)
            IconButton(
              onPressed: ref.read(playStartProvider.notifier).clear,
              tooltip: l10n.cancel,
              icon: const Icon(Icons.close),
            ),
        ],
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  // The position is at the top, and what leads to it may be further down.
                  key: ValueKey(from == null),
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  children: [
                    const PairingBar(),
                    if (from case (:final position, :final side)) ...[
                      StartPreview(
                        from,
                        text: position.turn == side ? l10n.youMoveFirst : l10n.computerMovesFirst,
                      ),
                      ImpossibleStartNotice(position: position),
                      Chess960Notice(position: position, opponent: opponent),
                    ],
                    TwoColumns(
                      minWidth: _minColumn,
                      gap: 0,
                      left: [
                        _Section(
                          title: l10n.opponent,
                          children: [OpponentPicker(opponentChoices, hasRecord: true)],
                        ),
                      ],
                      right: [
                        _Section(
                          title: l10n.yourSide,
                          children: [
                            if (from case (:final position, :final side))
                              ChoiceBar<Side>(
                                choices: [
                                  (value: Side.white, label: l10n.white, icon: null),
                                  (value: Side.black, label: l10n.black, icon: null),
                                ],
                                selected: side,
                                onSelected: (side) =>
                                    ref.read(playStartProvider.notifier).select(position, side),
                              )
                            else
                              ChoiceBar<SideChoice>(
                                choices: [
                                  (value: SideChoice.white, label: l10n.white, icon: null),
                                  (value: SideChoice.random, label: l10n.randomSide, icon: null),
                                  (value: SideChoice.black, label: l10n.black, icon: null),
                                ],
                                selected: ref.watch(sideChoiceProvider),
                                onSelected: (side) =>
                                    unawaited(ref.read(sideChoiceProvider.notifier).select(side)),
                              ),
                          ],
                        ),
                        _Section(
                          title: l10n.clock,
                          children: [
                            Text(
                              l10n.explainClock,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 8),
                            const ClockPicker(),
                          ],
                        ),
                        // Maia has only learnt from ordinary games, and the old programs know no others.
                        if (from == null && opponent is StockfishOpponent)
                          _Section(
                            title: l10n.startPosition,
                            children: [
                              ChoiceBar<StartKind>(
                                choices: [
                                  (
                                    value: StartKind.ordinary,
                                    label: l10n.ordinaryStart,
                                    icon: null,
                                  ),
                                  (value: StartKind.chess960, label: 'Chess960', icon: null),
                                ],
                                selected: ref.watch(startKindProvider),
                                onSelected: (kind) =>
                                    unawaited(ref.read(startKindProvider.notifier).select(kind)),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                l10n.aboutChess960,
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        if (from == null) const PastedStart(),
                        const HelpChoice(),
                        ListTile(
                          title: Text(l10n.whilePlaying),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.go(PlayOptions.path),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: PageWidth.choices.pixels),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: (from?.position.hasTooManyPieces ?? false) ? null : start,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(l10n.startGame),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The position from which the game will begin.
class StartPreview extends ConsumerWidget {
  const StartPreview(this.start, {super.key, required this.text});

  final PlayStart start;

  /// Says who begins.
  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (:position, :side) = start;
    // Whether there is a game that this one replaces.
    final endsGame = ref.watch(
      playProvider.select(
        (state) =>
            state != null &&
            state.end == null &&
            state.line.moves.length >= PlayController.minMovesToKeep,
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Row(
        children: [
          MiniBoard(fen: position.fen, size: 144, orientation: side),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(text, style: theme.textTheme.bodyLarge),
                if (endsGame) ...[
                  const SizedBox(height: 8),
                  Text(
                    l10n.replacesGame,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ...children,
      ],
    ),
  );
}

/// A choice of the kind of opponent, of one of the bots, and of how strong it should be.
class OpponentPicker extends ConsumerWidget {
  const OpponentPicker(this.choices, {super.key, this.hasRecord = false});

  final OpponentChoices choices;

  /// Whether to tell how the user has done against the opponent.
  final bool hasRecord;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final opponent = ref.watch(choices.opponent);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceBar<OpponentKind>(
          choices: [
            (value: OpponentKind.maia, label: 'Maia', icon: Icons.face),
            (value: OpponentKind.bots, label: l10n.bots, icon: Icons.smart_toy_outlined),
            (value: OpponentKind.stockfish, label: 'Stockfish', icon: Icons.memory),
          ],
          selected: ref.watch(choices.kind),
          onSelected: (kind) => unawaited(ref.read(choices.kind.notifier).select(kind)),
        ),
        const SizedBox(height: 12),
        if (opponent is CharacterOpponent || opponent is ClassicOpponent) ...[
          BotPicker(choices.bot),
          const SizedBox(height: 12),
        ],
        _About(opponent, choices),
        if (hasRecord) RecordTile(opponent),
      ],
    );
  }
}

/// What kind of opponent it is, and how strong it should be.
class _About extends ConsumerWidget {
  const _About(this.opponent, this.choices);

  final Opponent opponent;

  /// What led to the [opponent].
  final OpponentChoices choices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final (text, strength) = switch (opponent) {
      MaiaOpponent() => (
        l10n.aboutMaia,
        _Strength(provider: choices.maiaRating, labelOf: l10n.ratingIs),
      ),
      CharacterOpponent(:final character) => (
        character.about(l10n),
        _Strength(provider: choices.characterRating, labelOf: l10n.ratingIs),
      ),
      ClassicOpponent(:final classic) => (
        classic.about(l10n),
        _Strength(
          provider: choices.classicLevel,
          most: classic.levels,
          labelOf: (level) => l10n.levelOf(level, classic.levels),
          detailOf: (level) =>
              l10n.looksAhead(classic.depths[level - 1], classic.strengths[level - 1]),
        ),
      ),
      StockfishOpponent() => (
        l10n.aboutStockfish,
        _Strength(
          provider: choices.stockfishLevel,
          labelOf: (level) => l10n.levelOf(level, StockfishOpponent.levels),
        ),
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(text, style: faint),
        const SizedBox(height: 12),
        // The key keeps one slider from becoming another: it would ask for the label of its old place, which
        // the other may not have.
        KeyedSubtree(key: ValueKey((strength.provider, strength.most)), child: strength),
      ],
    );
  }
}

/// A choice from numbers that go up in equal steps.
class _Strength extends ConsumerWidget {
  const _Strength({required this.provider, this.most, required this.labelOf, this.detailOf});

  final SettingProvider<int> provider;

  /// The highest number that can be chosen here, if that is not the highest there is.
  final int? most;

  final String Function(int value) labelOf;
  final String Function(int value)? detailOf;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final setting = ref.read(provider.notifier);
    final choices = [
      for (final choice in setting.choices.values)
        if (most == null || choice <= most!) choice,
    ];
    final selected = math.min(ref.watch(provider), choices.last);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // The slider says the same to a screen reader.
        ExcludeSemantics(child: Text(labelOf(selected), style: theme.textTheme.titleLarge)),
        if (detailOf case final detailOf?)
          Text(
            detailOf(selected),
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
        Slider(
          value: choices.indexOf(selected).toDouble(),
          max: choices.length - 1,
          divisions: choices.length - 1,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
          semanticFormatterCallback: (index) => labelOf(choices[index.round()]),
          onChanged: (index) => unawaited(setting.select(choices[index.round()])),
        ),
      ],
    );
  }
}

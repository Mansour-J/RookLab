import 'dart:async';
import 'dart:math' as math;

import 'package:dartchess/dartchess.dart' show Chess, Side;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chess/chess960.dart';
import 'package:rooklab/chessboard/mini_board.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_prompt.dart';
import 'package:rooklab/features/play/bot_picker.dart';
import 'package:rooklab/features/play/bot_words.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/help_switches.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/play/play_options.dart';
import 'package:rooklab/features/play/play_start.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/storage/setting.dart';

/// Lets the user choose an opponent, a side and a clock.
class PlaySetup extends ConsumerWidget {
  const PlaySetup({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final opponent = ref.watch(chosenOpponentProvider);
    final from = ref.watch(playStartProvider);
    final hasGame = ref.watch(
      playProvider.select(
        (state) =>
            state != null &&
            state.end == null &&
            state.line.moves.length >= PlayController.minMovesToKeep,
      ),
    );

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

    return Scaffold(
      appBar: AppBar(
        title: Text(from == null ? l10n.destinationPlay : l10n.playFromPosition),
        actions: [
          if (from != null)
            IconButton(
              onPressed: ref.read(playStartProvider.notifier).clear,
              tooltip: l10n.cancel,
              icon: const Icon(Icons.close),
            ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    children: [
                      if (from != null) _Start(from, endsGame: hasGame),
                      _Section(
                        title: l10n.opponent,
                        children: [
                          ChoiceBar<OpponentKind>(
                            choices: [
                              (value: OpponentKind.maia, label: 'Maia', icon: Icons.face),
                              (
                                value: OpponentKind.bots,
                                label: l10n.bots,
                                icon: Icons.smart_toy_outlined,
                              ),
                              (
                                value: OpponentKind.stockfish,
                                label: 'Stockfish',
                                icon: Icons.memory,
                              ),
                            ],
                            selected: ref.watch(opponentKindProvider),
                            onSelected: (kind) =>
                                unawaited(ref.read(opponentKindProvider.notifier).select(kind)),
                          ),
                          const SizedBox(height: 12),
                          if (opponent is CharacterOpponent || opponent is ClassicOpponent) ...[
                            const BotPicker(),
                            const SizedBox(height: 12),
                          ],
                          _About(opponent),
                        ],
                      ),
                      // Maia has only learnt from ordinary games, and the old programs know no others.
                      if (from == null && opponent is StockfishOpponent)
                        _Section(
                          title: l10n.startPosition,
                          children: [
                            ChoiceBar<StartKind>(
                              choices: [
                                (value: StartKind.ordinary, label: l10n.ordinaryStart, icon: null),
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
                          const _Clocks(),
                        ],
                      ),
                      const HelpChoice(),
                      ListTile(
                        title: Text(l10n.whilePlaying),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.go(PlayOptions.path),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: start,
                      icon: const Icon(Icons.play_arrow),
                      label: Text(l10n.startGame),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The position from which the game will begin.
class _Start extends StatelessWidget {
  const _Start(this.start, {required this.endsGame});

  final PlayStart start;

  /// Whether there is a game that this one replaces.
  final bool endsGame;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final (:position, :side) = start;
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
                Text(
                  position.turn == side ? l10n.youMoveFirst : l10n.computerMovesFirst,
                  style: theme.textTheme.bodyLarge,
                ),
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

/// What kind of opponent it is, and how strong it should be.
class _About extends ConsumerWidget {
  const _About(this.opponent);

  final Opponent opponent;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final faint = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final (text, strength) = switch (opponent) {
      MaiaOpponent() => (
        l10n.aboutMaia,
        _Strength(provider: maiaRatingProvider, labelOf: l10n.ratingIs),
      ),
      CharacterOpponent(:final character) => (
        character.about(l10n),
        _Strength(provider: characterRatingProvider, labelOf: l10n.ratingIs),
      ),
      ClassicOpponent(:final classic) => (
        classic.about(l10n),
        _Strength(
          provider: classicLevelProvider,
          most: classic.levels,
          labelOf: (level) => l10n.levelOf(level, classic.levels),
          detailOf: (level) =>
              l10n.looksAhead(classic.depths[level - 1], classic.strengths[level - 1]),
        ),
      ),
      StockfishOpponent() => (
        l10n.aboutStockfish,
        _Strength(
          provider: stockfishLevelProvider,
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

class _Clocks extends ConsumerWidget {
  const _Clocks();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final setting = ref.read(timeControlProvider.notifier);
    final selected = ref.watch(timeControlProvider);
    return Wrap(
      spacing: 8,
      children: [
        for (final control in setting.choices.values)
          ChoiceChip(
            showCheckmark: false,
            label: Text(
              control?.name ?? l10n.noClock,
              semanticsLabel: control == null
                  ? null
                  : l10n.spokenTimeControl(control.minutes, control.increment),
            ),
            selected: control == selected,
            onSelected: (_) {
              unawaited(setting.select(control));
              SelectionFeedback.give(context);
            },
          ),
      ],
    );
  }
}

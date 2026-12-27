import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/features/books/book_settings.dart';
import 'package:rooklab/l10n/app_localizations.dart';

/// Lets the user say how they like to read. What they choose counts at once.
Future<void> showReadingSettings(BuildContext context) =>
    showDialog(context: context, builder: (_) => const _ReadingSettings());

class _ReadingSettings extends ConsumerWidget {
  const _ReadingSettings();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
    // An AlertDialog wants to know how wide a ChoiceBar would like to be, which that cannot say.
    return Dialog(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.readingSettings,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(l10n.turnPages),
                    title(l10n.textSize),
                    ChoiceBar(
                      choices: [
                        (value: BookTextSize.small, label: l10n.textSmall, icon: null),
                        (value: BookTextSize.normal, label: l10n.textNormal, icon: null),
                        (value: BookTextSize.large, label: l10n.textLarge, icon: null),
                        (value: BookTextSize.veryLarge, label: l10n.textVeryLarge, icon: null),
                      ],
                      selected: ref.watch(bookTextSizeProvider),
                      onSelected: (size) =>
                          unawaited(ref.read(bookTextSizeProvider.notifier).select(size)),
                    ),
                    title(l10n.bookPace),
                    ChoiceBar(
                      choices: [
                        for (final seconds in const [1, 2, 4, 8])
                          (value: seconds, label: '$seconds', icon: null),
                      ],
                      selected: ref.watch(bookPaceProvider),
                      onSelected: (pace) =>
                          unawaited(ref.read(bookPaceProvider.notifier).select(pace)),
                    ),
                    SwitchTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(l10n.playsVariations),
                      value: ref.watch(bookPlaysVariationsProvider),
                      onChanged: (isOn) =>
                          unawaited(ref.read(bookPlaysVariationsProvider.notifier).select(isOn)),
                    ),
                    title(l10n.guessFor),
                    ChoiceBar(
                      choices: [
                        (value: BookGuesses.both, label: l10n.guessBoth, icon: null),
                        (value: BookGuesses.white, label: l10n.white, icon: null),
                        (value: BookGuesses.black, label: l10n.black, icon: null),
                      ],
                      selected: ref.watch(bookGuessesProvider),
                      onSelected: (side) =>
                          unawaited(ref.read(bookGuessesProvider.notifier).select(side)),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 16, 12),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(onPressed: () => Navigator.pop(context), child: Text(l10n.close)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/app/router.dart';
import 'package:rooklab/design/messages.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/selection_feedback.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/features/settings/theme_mode.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/signals/signals.dart';

class RookLabApp extends ConsumerWidget {
  const RookLabApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
    title: 'RookLab',
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(ref.watch(appColorsProvider)),
    darkTheme: AppTheme.dark(ref.watch(appColorsProvider)),
    themeMode: ref.watch(themeModeProvider),
    themeAnimationDuration: Motion.of(context, Motion.standard),
    builder: (context, child) => SelectionFeedback(
      onSelected: () => ref.read(signalsProvider).give(Signal.select),
      child: MessageWidth(child: child!),
    ),
    routerConfig: ref.watch(routerProvider),
    // Not AppLocalizations.localizationsDelegates: those are for the Material library in the SDK.
    localizationsDelegates: const [
      AppLocalizations.delegate,
      ...GlobalMaterialLocalizations.delegates,
    ],
    // Our English is British. This makes the texts that come with Flutter British too.
    supportedLocales: const [Locale('en', 'GB')],
  );
}

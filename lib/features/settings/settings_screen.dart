import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/app_colors.dart';
import 'package:rooklab/design/brand_mark.dart';
import 'package:rooklab/design/choice_bar.dart';
import 'package:rooklab/design/motion.dart';
import 'package:rooklab/design/theme.dart';
import 'package:rooklab/design/window_size.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/features/settings/backup_section.dart';
import 'package:rooklab/features/settings/board_settings.dart';
import 'package:rooklab/features/settings/download_settings.dart';
import 'package:rooklab/features/settings/engine_settings_section.dart';
import 'package:rooklab/features/settings/feedback_dialog.dart';
import 'package:rooklab/features/settings/open_or_copy.dart';
import 'package:rooklab/features/settings/picture_choice.dart';
import 'package:rooklab/features/settings/signal_settings.dart';
import 'package:rooklab/features/settings/statistics_section.dart';
import 'package:rooklab/features/settings/theme_mode.dart';
import 'package:rooklab/features/settings/update_section.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:rooklab/updates/updates.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  static const _maxContentWidth = 640.0;

  final _scroll = ScrollController();
  final _updateButton = GlobalKey();

  @override
  void initState() {
    super.initState();
    ref.listenManual(updateHintProvider, (_, isShown) {
      if (isShown) _goToUpdate();
    }, fireImmediately: true);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The list only makes what is near the visible part. So this goes to the end, and from there up until
  /// the button is there. That takes a few frames.
  void _goToUpdate({int frames = 30, bool goesUp = false}) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (!mounted) return;
        if (_updateButton.currentContext case final button?) {
          unawaited(
            Scrollable.ensureVisible(
              button,
              alignment: 0.6,
              duration: Motion.of(context, Motion.standard),
            ),
          );
          return;
        }
        if (frames == 0) return;
        var isAtEnd = goesUp;
        if (_scroll.hasClients) {
          final position = _scroll.position;
          isAtEnd = goesUp || position.pixels >= position.maxScrollExtent;
          _scroll.jumpTo(
            isAtEnd
                ? math.max(0, position.pixels - position.viewportDimension)
                : position.maxScrollExtent,
          );
        }
        _goToUpdate(frames: frames - 1, goesUp: isAtEnd);
      })
      ..ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isCompact = WindowSize.of(context) == WindowSize.compact;

    final screen = Scaffold(
      appBar: isCompact ? AppBar(title: Text(l10n.destinationSettings)) : null,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final margin = math.max(16.0, (constraints.maxWidth - _maxContentWidth) / 2);
            return ListView(
              primary: true,
              padding: EdgeInsets.fromLTRB(margin, isCompact ? 0 : 32, margin, 32),
              children: [
                if (!isCompact)
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.destinationSettings,
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                _Section(title: l10n.appearance, child: const _ThemeSetting()),
                _Section(title: l10n.destinationBoard, child: const BoardSettings()),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(l10n.marks),
                  subtitle: Text(l10n.explainMarks),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.go('/settings/marks'),
                ),
                _Section(
                  title: l10n.destinationPlay,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(l10n.whilePlaying),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.go('/settings/play'),
                  ),
                ),
                _Section(
                  title: Signals.canVibrate ? l10n.soundsAndVibration : l10n.sounds,
                  child: const SignalSettings(),
                ),
                _Section(title: l10n.engine, child: const EngineSettingsSection()),
                if (ref.watch(downloadsProvider).values.any((status) => status is! BuiltIn))
                  _Section(title: l10n.downloads, child: const DownloadSettings()),
                _Section(title: l10n.backup, child: const BackupSection()),
                if (ref.watch(offersUpdatesProvider))
                  _Section(
                    title: l10n.updates,
                    child: UpdateSection(nextStepKey: _updateButton),
                  ),
                if (ref.watch(statisticsTargetProvider) != null)
                  _Section(title: l10n.statistics, child: const StatisticsSection()),
                _Section(title: l10n.about, child: const _About()),
              ],
            );
          },
        ),
      ),
    );
    return PrimaryScrollController(controller: _scroll, child: screen);
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 28, bottom: 12),
          child: Semantics(
            container: true,
            header: true,
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(color: theme.colorScheme.primary),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

class _ThemeSetting extends ConsumerWidget {
  const _ThemeSetting();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final colors = ref.watch(appColorsProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ChoiceBar(
          choices: [
            (
              value: ThemeMode.system,
              label: l10n.themeSystem,
              icon: Icons.brightness_auto_outlined,
            ),
            (value: ThemeMode.light, label: l10n.themeLight, icon: Icons.light_mode_outlined),
            (value: ThemeMode.dark, label: l10n.themeDark, icon: Icons.dark_mode_outlined),
          ],
          selected: ref.watch(themeModeProvider),
          onSelected: (mode) => unawaited(ref.read(themeModeProvider.notifier).select(mode)),
        ),
        const SizedBox(height: 16),
        SettingTitle(l10n.appColors, value: colors.label(l10n)),
        PictureChoice(
          choices: AppColors.values,
          selected: colors,
          labelOf: (choice) => choice.label(l10n),
          onSelected: ref.read(appColorsProvider.notifier).select,
          builder: (choice) => ColoredBox(
            color:
                (Theme.of(context).brightness == Brightness.light
                        ? AppTheme.light(choice)
                        : AppTheme.dark(choice))
                    .colorScheme
                    .primary,
          ),
        ),
      ],
    );
  }
}

class _About extends ConsumerWidget {
  const _About();

  static final _privacyPolicy = Uri.https('rooklab.mansour.co.nz', '/privacy.html');

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final detailStyle = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final version = l10n.versionNumber(appVersion);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const BrandMark(size: 40),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('RookLab', style: theme.textTheme.titleMedium),
                      Text(version, style: detailStyle),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(l10n.aboutPrivacy, style: detailStyle),
              if (ref.watch(looksForUpdatesProvider)) ...[
                const SizedBox(height: 4),
                Text(l10n.aboutLookingForUpdates, style: detailStyle),
              ],
              const SizedBox(height: 4),
              Text(l10n.aboutLicence, style: detailStyle),
            ],
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.sendFeedback),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showFeedbackDialog(context),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.privacyPolicy),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => openOrCopy(context, ref, _privacyPolicy),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(l10n.openSourceLicences),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => showLicensePage(
            context: context,
            applicationName: 'RookLab',
            applicationVersion: version,
            useRootNavigator: true,
          ),
        ),
      ],
    );
  }
}

extension on AppColors {
  String label(AppLocalizations l10n) => switch (this) {
    AppColors.petrol => l10n.colorPetrol,
    AppColors.blue => l10n.colorBlue,
    AppColors.violet => l10n.colorViolet,
    AppColors.green => l10n.colorGreen,
    AppColors.brown => l10n.colorBrown,
    AppColors.slate => l10n.colorSlate,
    AppColors.paper => l10n.colorPaper,
  };
}

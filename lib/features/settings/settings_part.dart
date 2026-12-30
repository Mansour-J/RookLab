import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/chessboard/board_appearance.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/features/settings/about_section.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/features/settings/appearance_section.dart';
import 'package:rooklab/features/settings/backup_section.dart';
import 'package:rooklab/features/settings/board_gallery.dart';
import 'package:rooklab/features/settings/board_settings.dart';
import 'package:rooklab/features/settings/download_settings.dart';
import 'package:rooklab/features/settings/engine_settings_section.dart';
import 'package:rooklab/features/settings/signal_settings.dart';
import 'package:rooklab/features/settings/statistics_section.dart';
import 'package:rooklab/features/settings/theme_mode.dart';
import 'package:rooklab/features/settings/update_section.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/signals/signals.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:rooklab/updates/updates.dart';

/// The pages of the settings, in order. Whoever wants to write to us finds that at the end, as the privacy policy says.
enum SettingsPart {
  appearance(Icons.palette_outlined),
  board(Icons.grid_on_outlined),
  play(Icons.play_circle_outline),
  sounds(Icons.volume_up_outlined),
  engine(Icons.memory),
  downloads(Icons.download),
  backup(Icons.save_alt),
  updates(Icons.system_update_alt),
  statistics(Icons.bar_chart),
  about(Icons.info_outline);

  const SettingsPart(this.icon);

  final IconData icon;

  /// The address of its page.
  String get location => '/settings/$name';

  /// Those that there are on this system.
  static List<SettingsPart> all(WidgetRef ref) => [
    for (final part in values)
      if (switch (part) {
        downloads => ref.watch(downloadsProvider).values.any((status) => status is! BuiltIn),
        updates => ref.watch(offersUpdatesProvider),
        statistics => ref.watch(statisticsTargetProvider) != null,
        _ => true,
      })
        part,
  ];

  String title(AppLocalizations l10n) => switch (this) {
    appearance => l10n.appearance,
    board => l10n.boardAndPieces,
    play => l10n.whilePlaying,
    sounds => Signals.canVibrate ? l10n.soundsAndVibration : l10n.sounds,
    engine => l10n.engine,
    downloads => l10n.downloads,
    backup => l10n.backup,
    updates => l10n.updates,
    statistics => l10n.statistics,
    about => l10n.about,
  };

  /// What is set, or what there is to do.
  String summary(AppLocalizations l10n, WidgetRef ref) => switch (this) {
    appearance => [
      switch (ref.watch(themeModeProvider)) {
        ThemeMode.system => l10n.themeSystem,
        ThemeMode.light => l10n.themeLight,
        ThemeMode.dark => l10n.themeDark,
      },
      ref.watch(appColorsProvider).label(l10n),
    ].join(', '),
    board => [
      ref.watch(boardDesignProvider).labelIn(l10n),
      ref.watch(pieceDesignProvider).label,
    ].join(', '),
    play => l10n.aboutWhilePlaying,
    sounds => [
      if (ref.watch(soundIsOnProvider)) ref.watch(soundSetProvider).label(l10n) else l10n.noSounds,
      if (Signals.canVibrate && ref.watch(vibrationIsOnProvider)) l10n.vibrates,
    ].join(', '),
    engine => [
      switch (ref.watch(engineDepthProvider)) {
        final depth? => l10n.depthNumber(depth),
        null => l10n.unlimitedDepth,
      },
      l10n.numberOfLines(ref.watch(engineLinesProvider)),
    ].join(', '),
    downloads => () {
      final all = [
        for (final status in ref.watch(downloadsProvider).values)
          if (status is! BuiltIn) status,
      ];
      return l10n.downloadedOf(all.where((status) => status.isReady).length, all.length);
    }(),
    backup => l10n.aboutBackupInShort,
    updates => switch (ref.watch(updatesProvider)) {
      UpdateFound(:final release) => l10n.updateAvailable('${release.version}'),
      _ => l10n.installedVersion(appVersion),
    },
    statistics => ref.watch(countsUseProvider) ? l10n.isOn : l10n.isOff,
    about => l10n.versionNumber(appVersion),
  };

  /// What there is on its page. Another feature has the one about playing.
  Widget get section => switch (this) {
    appearance => const AppearanceSection(),
    board => const Column(children: [BoardSettings(), _Marks()]),
    play => const SizedBox(),
    sounds => const SignalSettings(),
    engine => const EngineSettingsSection(),
    downloads => const DownloadSettings(),
    backup => const BackupSection(),
    updates => const UpdateSection(),
    statistics => const StatisticsSection(),
    about => const AboutSection(),
  };
}

class _Marks extends StatelessWidget {
  const _Marks();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(l10n.marks),
      subtitle: Text(l10n.explainMarks),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.go('${SettingsPart.board.location}/marks'),
    );
  }
}

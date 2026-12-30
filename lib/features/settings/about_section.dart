import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/design/brand_mark.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/features/settings/feedback_dialog.dart';
import 'package:rooklab/features/settings/open_or_copy.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/updates/update_installer.dart';

/// Who made the app, what it does with data, and a way to write to them.
class AboutSection extends ConsumerWidget {
  const AboutSection({super.key});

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

import 'dart:async';

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/downloads/download_words.dart' show megabytes;
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/features/settings/backup_section.dart';
import 'package:rooklab/features/settings/open_or_copy.dart';
import 'package:rooklab/l10n/app_localizations.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/update_installer.dart';
import 'package:rooklab/updates/updates.dart';

/// Says whether there is a new version. One that the user has to install is in front of the whole app, so it is not
/// here as well.
class UpdateSection extends ConsumerWidget {
  const UpdateSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(updatesProvider).isRequired ? const SizedBox.shrink() : const UpdateSteps();
}

/// What is known of a new version, and the button for the next step to it.
class UpdateSteps extends ConsumerWidget {
  const UpdateSteps({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final status = ref.watch(updatesProvider);
    final updates = ref.read(updatesProvider.notifier);
    final restarts = ref.watch(updateInstallerProvider).restarts;

    void check() => unawaited(updates.check(appVersion));
    void install() => unawaited(updates.install());

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: switch (status) {
        NotChecked() || CheckingForUpdate() || UpToDate() => [
          _Status(switch (status) {
            CheckingForUpdate() => l10n.checkingForUpdates,
            UpToDate() => l10n.upToDate(appVersion),
            _ => l10n.installedVersion(appVersion),
          }, details: l10n.aboutUpdates),
          _Actions([
            OutlinedButton.icon(
              onPressed: status is CheckingForUpdate ? null : check,
              icon: const Icon(Icons.refresh),
              label: Text(l10n.checkForUpdates),
            ),
          ]),
        ],
        UpdateByHand(:final release, :final reason) => [
          _Status(l10n.updateAvailable('${release.version}'), details: reason.inWords(l10n)),
          _Notes(release.notes),
          _Actions([_PageButton(release, isNextStep: status.isRequired)]),
        ],
        UpdateAvailable(:final release, :final package) => [
          _Status(
            l10n.updateAvailable('${release.version}'),
            details:
                '${l10n.aboutNewVersion(appVersion, megabytes(package.bytes))} '
                '${restarts ? l10n.aboutRestart : l10n.aboutSystemInstaller}',
          ),
          _Notes(release.notes),
          _Actions([
            FilledButton.icon(
              onPressed: updates.update,
              icon: const Icon(Icons.download),
              label: Text(l10n.updateForFree),
            ),
          ]),
        ],
        UpdateArriving(:final release, :final package, :final received) => [
          _Status(
            l10n.updateArriving('${release.version}'),
            details: l10n.downloadProgress(megabytes(received), megabytes(package.bytes)),
          ),
          const SizedBox(height: 8),
          // The text says it too.
          ExcludeSemantics(child: LinearProgressIndicator(value: received / package.bytes)),
        ],
        UpdatePreparing() => [
          _Status(l10n.updatePreparing),
          const SizedBox(height: 8),
          const ExcludeSemantics(child: LinearProgressIndicator()),
        ],
        UpdateReady(isInstalling: true) when restarts => [
          _Status(l10n.installingUpdate),
          const SizedBox(height: 8),
          const ExcludeSemantics(child: LinearProgressIndicator()),
        ],
        // Also while Android asks. It does not always say that the user has turned away from its question.
        UpdateReady(:final release) => [
          _Status(
            l10n.updateReady('${release.version}'),
            details: restarts ? l10n.aboutRestart : l10n.aboutSystemInstaller,
          ),
          _Actions([
            FilledButton.icon(
              onPressed: install,
              icon: Icon(restarts ? Icons.restart_alt : Icons.install_mobile),
              label: Text(restarts ? l10n.restartToUpdate : l10n.install),
            ),
          ]),
        ],
        UpdateFailed(:final problem, :final before) => [
          _Status(problem.inWords(l10n), isProblem: true),
          _Actions([
            if (problem != UpdateProblem.broken)
              OutlinedButton.icon(
                onPressed: switch (before) {
                  UpdateReady() => install,
                  null => check,
                  _ => updates.update,
                },
                icon: const Icon(Icons.refresh),
                label: Text(l10n.tryAgain),
              ),
            if (before != null) _PageButton(before.release),
            // Android only takes the other one when this one is gone, and the games with it.
            if (problem == UpdateProblem.conflict || problem == UpdateProblem.refused)
              const SaveBackupButton(),
          ]),
        ],
      },
    );
  }
}

/// What is the case. Screen readers say it when it changes.
class _Status extends StatelessWidget {
  const _Status(this.text, {this.details, this.isProblem = false});

  final String text;
  final String? details;
  final bool isProblem;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Text(
            text,
            style: isProblem
                ? theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.error)
                : theme.textTheme.bodyLarge,
          ),
        ),
        // Not a part of the above, or every megabyte would be read out.
        if (details case final details?)
          Text(
            details,
            style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
          ),
      ],
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions(this.children);

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Wrap(spacing: 8, runSpacing: 8, children: children),
  );
}

/// What is new. Only the beginning, if it is long.
class _Notes extends StatefulWidget {
  const _Notes(this.text);

  final String text;

  @override
  State<_Notes> createState() => _NotesState();
}

class _NotesState extends State<_Notes> {
  static const _few = 4;
  static const _short = 320;

  bool _isOpen = false;

  @override
  Widget build(BuildContext context) {
    if (widget.text.isEmpty) return const SizedBox.shrink();
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isLong = widget.text.length > _short || '\n'.allMatches(widget.text).length >= _few * 2;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 4),
          child: Semantics(
            header: true,
            child: Text(l10n.whatIsNew, style: theme.textTheme.titleSmall),
          ),
        ),
        Text(
          widget.text,
          maxLines: isLong && !_isOpen ? _few : null,
          overflow: isLong && !_isOpen ? TextOverflow.ellipsis : null,
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        if (isLong && !_isOpen)
          TextButton(
            onPressed: () => setState(() => _isOpen = true),
            // In line with the text above.
            style: TextButton.styleFrom(padding: EdgeInsets.zero),
            child: Text(l10n.showEverything),
          ),
      ],
    );
  }
}

/// Leads to the page of a [release]. [isNextStep] if the user has to get it there.
class _PageButton extends ConsumerWidget {
  const _PageButton(this.release, {this.isNextStep = false});

  final AppRelease release;
  final bool isNextStep;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    void open() => unawaited(openOrCopy(context, ref, release.page));
    const icon = Icon(Icons.open_in_new);
    return isNextStep
        ? FilledButton.icon(onPressed: open, icon: icon, label: Text(l10n.updateForFree))
        : OutlinedButton.icon(onPressed: open, icon: icon, label: Text(l10n.openReleasePage));
  }
}

extension on ByHand {
  String inWords(AppLocalizations l10n) => switch (this) {
    ByHand.system when defaultTargetPlatform == TargetPlatform.macOS => l10n.updateByHandMac,
    ByHand.system => l10n.updateByHandSystem,
    ByHand.store => l10n.updateByHandStore,
    ByHand.folder => l10n.updateByHandFolder,
    ByHand.development => l10n.updateByHandDevelopment,
    ByHand.noPackage => l10n.updateByHandNoPackage,
  };
}

extension on UpdateProblem {
  String inWords(AppLocalizations l10n) => switch (this) {
    UpdateProblem.notConnected => l10n.updateNotConnected,
    UpdateProblem.siteFailed => l10n.updateSiteFailed,
    UpdateProblem.oddAnswer => l10n.updateOddAnswer,
    UpdateProblem.wrongFile => l10n.updateWrongFile,
    UpdateProblem.notSaved => l10n.updateNotSaved,
    UpdateProblem.otherWindow => l10n.updateOtherWindow,
    UpdateProblem.notReplaced => l10n.updateNotReplaced,
    UpdateProblem.notStarted => l10n.updateNotStarted,
    UpdateProblem.broken => l10n.updateBroken,
    UpdateProblem.refused => l10n.updateRefused,
    UpdateProblem.blocked => l10n.updateBlocked,
    UpdateProblem.conflict => l10n.updateConflict,
    UpdateProblem.incompatible => l10n.updateIncompatible,
  };
}

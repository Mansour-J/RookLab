// Checks that hold for every screen, at every size: text is readable, controls are large enough to tap
// and have a label and a role.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/play_tabs.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';
import '../support/contrast.dart';
import '../support/document_screens.dart';
import '../support/downloads.dart';
import '../support/engine_options.dart';
import '../support/every_screen.dart';
import '../support/roles.dart';
import '../support/scan_screens.dart';
import '../support/updates.dart';

const _tightTapTargets = MinimumTapTargetGuideline(
  size: Size(48, 36),
  link: 'https://www.w3.org/WAI/WCAG22/Understanding/target-size-minimum',
);

void main() {
  for (final MapEntry(key: name, value: screen) in Screens.all.entries) {
    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      testWidgets(
        'meets the accessibility guidelines on a $name, ${theme.name}',
        variant: platformOf(screen),
        (tester) async {
          final semantics = tester.ensureSemantics();
          storePreferences({PreferenceKey.themeMode.storageKey: theme.name});
          await tester.startApp(screen: screen);
          Future<void> check(String name) async {
            if (screen != Screens.desktop) {
              // The tabs and the moves are lower while playing on a phone, to have room for more of them. Swiping
              // and the buttons for back and forward do the same.
              final isTight =
                  name.startsWith('play, ') && find.byType(PlayTabs).evaluate().isNotEmpty;
              await expectLater(
                tester,
                meetsGuideline(isTight ? _tightTapTargets : androidTapTargetGuideline),
                reason: name,
              );
            }
            await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: name);
            await expectEnoughContrast(tester, reason: name);
            expect(tappableWithoutRole(tester), isEmpty, reason: name);
          }

          await onEveryScreen(tester, check);
          final downloads = FakeDownloads();
          await tester.startApp(screen: screen, downloads: downloads);
          await onEveryDownload(tester, downloads, check);
          final installer = FakeInstaller();
          final site = FakeSite();
          await tester.startApp(
            screen: screen,
            updateInstaller: installer,
            overrides: site.overrides,
          );
          await onEveryUpdate(tester, installer, site, check);
          await onUpdatePrompt(tester, screen, check);
          await onEngineOptions(tester, screen, check);
          await onStatistics(tester, screen, check);
          await onDocuments(tester, screen, check);
          await onScan(tester, screen, check);
          semantics.dispose();
        },
      );
    }
  }
}

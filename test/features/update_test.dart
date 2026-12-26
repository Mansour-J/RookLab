import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/online/online_game.dart';
import 'package:rooklab/updates/android_installer.dart';
import 'package:rooklab/updates/app_release.dart';
import 'package:rooklab/updates/update_installer.dart';

import '../support/app.dart';
import '../support/every_screen.dart';
import '../support/updates.dart';

void main() {
  late FakeInstaller installer;
  late FakeSite site;

  Future<void> open(WidgetTester tester, {bool restarts = true, ByHand? byHand}) async {
    installer = FakeInstaller(restarts: restarts, byHand: byHand);
    site = FakeSite();
    await tester.startApp(updateInstaller: installer, overrides: site.overrides);
    await tester.openScreen('Settings');
    await tester.scrollToUpdates();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.scrollToUpdates();
    await tester.ensureVisible(find.text(text));
    await tester.pump();
    await tester.tap(find.text(text));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  Future<void> receive(WidgetTester tester, List<int> bytes) async {
    site.arriving.add(bytes);
    unawaited(site.arriving.close());
    await tester.pump();
    // The end of a stream does not wait for the clock of the test.
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('asks nobody until the user wants to know', (tester) async {
    await open(tester);
    expect(find.text('RookLab $appVersion is installed'), findsOneWidget);
    expect(web.asked, isEmpty);
    // What was left behind is put in order when the app starts, and it has said that it works.
    expect(installer.asked, ['start', 'confirm']);
  });

  testWidgets('leaves updates to Google Play in the package for it', (tester) async {
    await tester.startApp(overrides: [offersUpdatesProvider.overrideWithValue(false)]);
    await tester.openScreen('Settings');
    await tester.scrollUntilVisible(
      find.text('About'),
      300,
      scrollable: find
          .descendant(of: find.byType(SettingsScreen), matching: find.byType(Scrollable))
          .first,
    );
    expect(find.text('Backup'), findsWidgets);
    expect(find.text('Updates', skipOffstage: false), findsNothing);
    expect(find.text('Check for updates', skipOffstage: false), findsNothing);
  });

  for (final version in [appVersion, '0.9.9']) {
    testWidgets('does not offer $version', (tester) async {
      await open(tester);
      web.pages.addAll(releasePages(version));
      await tap(tester, 'Check for updates');
      expect(find.text('RookLab $appVersion is the newest version'), findsOneWidget);
      expect(web.asked, [latestReleaseAddress]);
    });
  }

  testWidgets('finds, downloads and installs a new version', (tester) async {
    await open(tester);
    web.pages.addAll(releasePages('10.0.0', content: List.filled(300, 7)));
    await tap(tester, 'Check for updates');
    expect(find.text('Version 10.0.0 is available'), findsOneWidget);
    expect(find.textContaining('Updates in the app itself'), findsOneWidget);
    await tap(tester, 'Update');
    site.arriving.add(List.filled(100, 7));
    await tester.pump();
    await tester.pump();
    expect(find.text('Downloading version 10.0.0'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, closeTo(1 / 3, 0.01));
    expect(installer.asked, isNot(contains('prepare 10.0.0')));
    await receive(tester, List.filled(200, 7));
    expect(find.text('Version 10.0.0 is ready'), findsOneWidget);
    expect(installer.asked.last, 'prepare 10.0.0');

    // What is on the board is saved before the app ends.
    savedTexts.clear();
    await tap(tester, 'Restart to update');
    expect(installer.asked.last, 'install');
    expect(find.text('Installing the new version'), findsOneWidget);
    // There is no way to do something else meanwhile.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.text('Installing the new version'), findsOneWidget);
    installer.installing.complete(true);
    await tester.pumpAndSettle();
  });

  testWidgets('goes back when the download is cancelled', (tester) async {
    await open(tester);
    web.pages.addAll(releasePages('10.0.0'));
    await tap(tester, 'Check for updates');
    await tap(tester, 'Update');
    await tester.tap(find.byTooltip('Cancel the update'));
    await tester.pump();
    expect(find.text('Version 10.0.0 is available'), findsOneWidget);
    // It ends when the next bytes arrive, and can be started again.
    await receive(tester, [1]);
    await tap(tester, 'Update');
    await receive(tester, [1, 2, 3]);
    expect(find.text('Version 10.0.0 is ready'), findsOneWidget);
  });

  for (final (name, bytes) in [
    ('another file', [1, 2, 4]),
    ('a part of it', [1, 2]),
    ('too much', [1, 2, 3, 4]),
  ]) {
    testWidgets('refuses $name', (tester) async {
      await open(tester);
      web.pages.addAll(releasePages('10.0.0'));
      await tap(tester, 'Check for updates');
      await tap(tester, 'Update');
      await receive(tester, bytes);
      expect(find.textContaining('not the right file'), findsOneWidget);
      expect(installer.asked, isNot(contains('prepare 10.0.0')));
      await tap(tester, 'Try again');
      await receive(tester, [1, 2, 3]);
      expect(find.text('Version 10.0.0 is ready'), findsOneWidget);
    });
  }

  testWidgets('refuses a package when the checksums disagree', (tester) async {
    await open(tester);
    web.pages.addAll(releasePages('10.0.0'));
    web.pages[addressOf('10.0.0', checksumsName)] = '${'0' * 64}  ${packageNames.last}';
    await tap(tester, 'Check for updates');
    await tap(tester, 'Update');
    await tester.pumpAndSettle();
    expect(find.textContaining('not the right file'), findsOneWidget);
  });

  testWidgets('says why it does not know of a new version', (tester) async {
    await open(tester);
    for (final (problem, text) in [
      (OnlineProblem.notConnected, 'The internet cannot be reached'),
      (OnlineProblem.tooManyRequests, 'GitHub does not answer'),
    ]) {
      web.problem = problem;
      await tap(tester, problem == OnlineProblem.notConnected ? 'Check for updates' : 'Try again');
      expect(find.textContaining(text), findsOneWidget);
    }
    web
      ..problem = null
      ..pages['$latestReleaseAddress'] = '{"message": "Something else"}';
    await tap(tester, 'Try again');
    expect(find.textContaining('does not understand'), findsOneWidget);
    web.pages.addAll(releasePages('10.0.0'));
    await tap(tester, 'Try again');
    expect(find.text('Version 10.0.0 is available'), findsOneWidget);
  });

  testWidgets('leads to the page if there is no package for the device', (tester) async {
    await open(tester);
    web.pages.addAll(releasePages('10.0.0', packages: packageNames.sublist(0, 2)));
    await tap(tester, 'Check for updates');
    expect(find.textContaining('no package for this kind of device'), findsOneWidget);
    expect(find.text('Update'), findsNothing);
    await tap(tester, 'Open its page');
    expect('${site.opened.single}', endsWith('/Mansour-J/RookLab/releases/tag/v10.0.0'));
  });

  testWidgets('copies the address if there is no browser', (tester) async {
    await open(tester, byHand: ByHand.store);
    final clipboard = FakeClipboard(tester.binding.defaultBinaryMessenger);
    site.hasBrowser = false;
    web.pages.addAll(releasePages('10.0.0'));
    await tap(tester, 'Check for updates');
    expect(find.textContaining('installed by a store'), findsOneWidget);
    await tap(tester, 'Open its page');
    expect(clipboard.text, 'https://github.com/Mansour-J/RookLab/releases/tag/v10.0.0');
    expect(find.textContaining('The address is copied'), findsOneWidget);
  });

  testWidgets('is still there when the installation fails', (tester) async {
    await open(tester);
    web.pages.addAll(releasePages('10.0.0'));
    await tap(tester, 'Check for updates');
    await tap(tester, 'Update');
    await receive(tester, [1, 2, 3]);
    await tap(tester, 'Restart to update');
    installer.installing.completeError(const UpdateException(UpdateProblem.notStarted));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.textContaining('the old one is back'), findsOneWidget);
    installer.installing = Completer();
    await tap(tester, 'Try again');
    expect(installer.asked.where((it) => it == 'install'), hasLength(2));
    installer.installing.complete(true);
    await tester.pumpAndSettle();
  });

  testWidgets('leaves the question to Android, which can be asked again', (tester) async {
    await open(tester, restarts: false);
    web.pages.addAll(releasePages('10.0.0'));
    await tap(tester, 'Check for updates');
    await tap(tester, 'Update');
    await receive(tester, [1, 2, 3]);
    expect(find.textContaining('Android asks you to confirm'), findsOneWidget);
    await tap(tester, 'Install');
    expect(find.byType(AlertDialog), findsNothing);
    installer.installing.complete(false);
    await tester.pumpAndSettle();
    expect(find.text('Version 10.0.0 is ready'), findsOneWidget);
  });

  testWidgets('tells a screen reader what changes, but not every megabyte', (tester) async {
    final semantics = tester.ensureSemantics();
    await open(tester);
    web.pages.addAll(releasePages('10.0.0', bytes: 30 << 20));
    await tap(tester, 'Check for updates');
    await tap(tester, 'Update');
    expect(
      tester.getSemantics(find.text('Downloading version 10.0.0')),
      matchesSemantics(label: 'Downloading version 10.0.0', isLiveRegion: true),
    );
    expect(
      tester.getSemantics(find.text('0 of 30 MB')).getSemanticsData().flagsCollection.isLiveRegion,
      isFalse,
    );
    await tester.tap(find.byTooltip('Cancel the update'));
    await tester.pump();
    semantics.dispose();
  });

  group('on Android', () {
    test('the new version is of the same kind as this one', () {
      for (final (processors, package) in [
        (['arm64-v8a'], 'RookLab-android-arm64.apk'),
        (['armeabi-v7a'], 'RookLab-android-arm32.apk'),
        (['arm64-v8a', 'armeabi-v7a', 'x86_64'], 'RookLab-android.apk'),
        (['x86_64'], 'RookLab-android.apk'),
        (<String>[], 'RookLab-android.apk'),
      ]) {
        for (final installer in [
          null,
          'app.rooklab',
          'com.android.shell',
          'com.google.android.packageinstaller',
          'com.miui.packageinstaller',
        ]) {
          expect(AndroidInstaller.planFor(installer: installer, processors: processors), (
            package: package,
            byHand: null,
          ));
        }
      }
    });

    test('stores keep what they have installed', () {
      for (final store in ['com.android.vending', 'org.fdroid.fdroid', 'com.example.store']) {
        final plan = AndroidInstaller.planFor(installer: store, processors: ['arm64-v8a']);
        expect(plan, (package: null, byHand: ByHand.store));
      }
    });
  });
}

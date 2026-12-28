import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/settings/app_version.dart';
import 'package:rooklab/features/settings/settings_screen.dart';
import 'package:rooklab/online/online_game.dart';

import '../support/app.dart';

void main() {
  const thanks = 'Thank you. Your message is on its way.';
  final message = find.byType(TextField).first;
  final email = find.byType(TextField).last;
  final dialog = find.byType(AlertDialog);

  Future<void> open(WidgetTester tester) async {
    await tester.startApp(onBoard: false);
    await tester.openScreen('Settings');
    await tester.openFeedback();
  }

  Future<void> write(WidgetTester tester, String text, {String? address}) async {
    await tester.enterText(message, text);
    if (address != null) await tester.enterText(email, address);
    await tester.pump();
  }

  /// The texts in the two fields.
  List<String> written(WidgetTester tester) => [
    for (final field in tester.widgetList<TextField>(find.byType(TextField)))
      field.controller!.text,
  ];

  VoidCallback? actionOf(WidgetTester tester, String label) =>
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, label)).onPressed;

  testWidgets('is above the privacy policy, and ready to be written', (tester) async {
    await tester.startApp(onBoard: false);
    await tester.openScreen('Settings');
    await tester.scrollUntilVisible(
      find.text('Privacy policy'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(
      tester.getCenter(find.text('Send feedback')).dy,
      lessThan(tester.getCenter(find.text('Privacy policy')).dy),
    );
    await tester.openFeedback();
    // Goes to the field with the focus.
    tester.testTextInput.enterText('Hello');
    await tester.pump();
    expect(written(tester), ['Hello', '']);
    expect(tester.widget<TextField>(email).keyboardType, TextInputType.emailAddress);
    expect(
      tester.getSemantics(email),
      isSemantics(label: 'Email address, if you want an answer', isTextField: true),
    );
    expect(web.asked, isEmpty);
  });

  testWidgets(
    'sends what the user has written, the version and the system, and nothing else',
    variant: const TargetPlatformVariant({TargetPlatform.android, TargetPlatform.windows}),
    (tester) async {
      await open(tester);
      await write(tester, ' Grüße & more\n\n1 + 1 = 2\n', address: ' ada@example.org ');
      await tester.tapAndSettle(find.text('Send'));
      expect(web.asked, [Uri.parse('https://rooklab.mansour.co.nz/')]);
      expect(web.sent, [
        {
          'form-name': 'feedback',
          'message': 'Grüße & more\n\n1 + 1 = 2',
          'email': 'ada@example.org',
          'version': appVersion,
          'system': defaultTargetPlatform.name,
          'bot-field': '',
        },
      ]);
      expect(dialog, findsNothing);
      expect(find.text(thanks), findsOneWidget);
      expect(find.byType(SettingsScreen), findsOneWidget);

      await tester.openFeedback();
      expect(written(tester), ['', '']);
    },
  );

  testWidgets('needs a message, but no address', (tester) async {
    await open(tester);
    await write(tester, ' \n ', address: 'ada@example.org');
    await tester.tapAndSettle(find.text('Send'));
    expect(web.asked, isEmpty);
    expect(dialog, findsOneWidget);

    await write(tester, 'Hello', address: ' ');
    await tester.tapAndSettle(find.text('Send'));
    expect(web.sent.single['email'], '');
  });

  testWidgets('sends nothing to answer to an address that is none', (tester) async {
    const wrong = 'This is not an email address.';
    await open(tester);
    for (final address in ['ada', 'ada@', '@example.org', 'ada @example.org', 'a@b@c']) {
      await write(tester, 'Hello', address: address);
      expect(find.text(wrong), findsNothing, reason: 'before Send is pressed');
      await tester.tapAndSettle(find.text('Send'));
      expect(find.text(wrong), findsOneWidget, reason: address);
    }
    expect(web.asked, isEmpty);

    await write(tester, 'Hello', address: 'ada@example.org');
    await tester.tapAndSettle(find.text('Send'));
    expect(web.sent, hasLength(1));
  });

  testWidgets('cannot be changed or sent again while it is on its way', (tester) async {
    await open(tester);
    web.sending = Completer();
    await write(tester, 'Hello');
    // Twice before the button can change.
    await tester.tap(find.text('Send'));
    await tester.tap(find.text('Send'));
    await tester.pumpAndSettle();
    expect(actionOf(tester, 'Sending…'), isNull);
    expect(tester.widgetList<TextField>(find.byType(TextField)).map((field) => field.enabled), [
      false,
      false,
    ]);
    expect(find.text(thanks), findsNothing);

    web.sending!.complete();
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    expect(find.text(thanks), findsOneWidget);
    expect(web.sent, hasLength(1));
  });

  for (final (problem, text) in [
    (
      OnlineProblem.notConnected,
      'The internet cannot be reached. Check the connection and try again.',
    ),
    (
      OnlineProblem.siteFailed,
      'Your message could not be delivered. Try again later. What you have written is kept until '
          'you close RookLab.',
    ),
  ]) {
    testWidgets('stays, and says so, if the problem is ${problem.name}', (tester) async {
      final semantics = tester.ensureSemantics();
      await open(tester);
      web.problem = problem;
      await write(tester, 'Hello', address: 'ada@example.org');
      await tester.tapAndSettle(find.text('Send'));
      expect(tester.getSemantics(find.text(text)), isSemantics(label: text, isLiveRegion: true));
      expect(find.text(thanks), findsNothing);
      expect(written(tester), ['Hello', 'ada@example.org']);

      web.problem = null;
      await tester.tapAndSettle(find.text('Send'));
      expect(dialog, findsNothing);
      expect(find.text(thanks), findsOneWidget);
      expect(web.sent, hasLength(2));
      semantics.dispose();
    });
  }

  testWidgets('shows what went wrong where there is little room', (tester) async {
    await open(tester);
    tester.resizeTo(const Size(640, 300));
    web.problem = OnlineProblem.siteFailed;
    await write(tester, 'Hello\n' * 9);
    await tester.tapAndSettle(find.text('Send'));
    expect(find.textContaining('could not be delivered').hitTestable(), findsOneWidget);
  });

  testWidgets('keeps what is written until the app is closed', (tester) async {
    await open(tester);
    await write(tester, 'Hello', address: 'ada@');
    await tester.tapAndSettle(find.text('Cancel'));
    await tester.openScreen('Games');
    await tester.openScreen('Settings');
    await tester.openFeedback();
    expect(written(tester), ['Hello', 'ada@']);
    // Next to the dialog.
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(dialog, findsNothing);
    await tester.openFeedback();
    expect(written(tester), ['Hello', 'ada@']);
    expect(web.asked, isEmpty);

    await open(tester);
    expect(written(tester), ['', '']);
  });

  group('closed while the message is on its way', () {
    Future<void> sendAndClose(WidgetTester tester) async {
      await open(tester);
      web.sending = Completer();
      await write(tester, 'Hello');
      await tester.tapAndSettle(find.text('Send'));
      await tester.tap(find.text('Cancel'));
    }

    testWidgets('it forgets the message once that is sent', (tester) async {
      await sendAndClose(tester);
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      web.sending!.complete();
      await tester.pumpAndSettle();
      expect(find.text(thanks), findsOneWidget);
      await tester.openFeedback();
      expect(written(tester), ['', '']);
    });

    testWidgets('it closes nothing else', (tester) async {
      await sendAndClose(tester);
      // The dialog has not disappeared yet.
      await tester.pump();
      expect(dialog, findsOneWidget);
      web.sending!.complete();
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(find.byType(SettingsScreen), findsOneWidget);
    });

    testWidgets('it still waits when it is opened again', (tester) async {
      await sendAndClose(tester);
      await tester.pumpAndSettle();
      await tester.openFeedback();
      expect(written(tester), ['Hello', '']);
      expect(actionOf(tester, 'Sending…'), isNull);
      web.sending!.complete();
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(web.sent, hasLength(1));
    });

    testWidgets('it says if that fails, and keeps the message', (tester) async {
      await sendAndClose(tester);
      await tester.pumpAndSettle();
      web
        ..problem = OnlineProblem.notConnected
        ..sending!.complete();
      await tester.pumpAndSettle();
      expect(find.text(thanks), findsNothing);
      expect(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.textContaining('could not be delivered'),
        ),
        findsOneWidget,
      );
      await tester.openFeedback();
      expect(written(tester), ['Hello', '']);
      expect(find.textContaining('The internet cannot be reached'), findsOneWidget);
    });
  });
}

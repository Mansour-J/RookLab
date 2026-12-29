import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/features/play/clock_picker.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';
import '../support/play.dart';

void main() {
  Finder chip(String label) => find.descendant(
    of: find.byType(ClockPicker),
    matching: find.widgetWithText(ChoiceChip, label),
  );

  Future<void> openChoices(WidgetTester tester) async {
    await tester.startApp(screen: Screens.tablet);
    await tester.openScreen('Play');
  }

  Future<void> tapTooltip(WidgetTester tester, String tooltip, int times) async {
    for (var i = 0; i < times; i++) {
      await tester.tapAndSettle(find.byTooltip(tooltip));
    }
  }

  testWidgets('a clock that few people use can be chosen, and is kept', (tester) async {
    await openChoices(tester);
    await tester.tapAndSettle(chip('15+10'));
    await tester.tapAndSettle(chip('Other clock'));
    expect(find.text('15 minutes for each side'), findsOneWidget);
    expect(find.text('10 seconds more for each move'), findsOneWidget);
    await tapTooltip(tester, 'One minute more', 3);
    await tapTooltip(tester, 'One second less', 9);
    expect(find.text('18 minutes for each side'), findsOneWidget);
    expect(find.text('1 second more for each move'), findsOneWidget);
    await tester.tapAndSettle(find.text('Use this clock'));
    expect(tester.widget<ChoiceChip>(chip('18+1')).selected, isTrue);
    expect(tester.widget<ChoiceChip>(chip('15+10')).selected, isFalse);

    await openChoices(tester);
    expect(tester.widget<ChoiceChip>(chip('18+1')).selected, isTrue);
    await tester.tapAndSettle(find.widgetWithText(FilledButton, 'Play'));
    expect(find.text('18:00'), findsNWidgets(2));
    await tester.stopPlaying();

    // From here it leads back to one that everybody knows.
    await tester.tapAndSettle(chip('18+1'));
    expect(find.text('18 minutes for each side'), findsOneWidget);
    await tapTooltip(tester, 'One minute less', 3);
    await tapTooltip(tester, 'One second more', 9);
    await tester.tapAndSettle(find.text('Use this clock'));
    expect(tester.widget<ChoiceChip>(chip('15+10')).selected, isTrue);
    expect(chip('Other clock'), findsOneWidget);
  });

  testWidgets('it has a minute at least, and three hours at most', (tester) async {
    await openChoices(tester);
    await tester.tapAndSettle(chip('Other clock'));
    final sliders = find.descendant(of: find.byType(AlertDialog), matching: find.byType(Slider));
    bool canPress(String tooltip) =>
        tester
            .widget<IconButton>(
              find.ancestor(of: find.byTooltip(tooltip), matching: find.byType(IconButton)),
            )
            .onPressed !=
        null;
    for (final (offset, minutes, seconds, off, on) in const [
      (-900.0, '1 minute for each side', 'No seconds added', 'less', 'more'),
      (900.0, '180 minutes for each side', '60 seconds more for each move', 'more', 'less'),
    ]) {
      for (var index = 0; index < 2; index++) {
        await tester.timedDrag(
          sliders.at(index),
          Offset(offset, 0),
          const Duration(milliseconds: 200),
        );
        await tester.pumpAndSettle();
      }
      expect(find.text(minutes), findsOneWidget);
      expect(find.text(seconds), findsOneWidget);
      for (final unit in ['minute', 'second']) {
        expect(canPress('One $unit $off'), isFalse, reason: '$unit $off');
        expect(canPress('One $unit $on'), isTrue, reason: '$unit $on');
      }
    }
    // Nothing changes without a yes.
    await tester.tapAndSettle(find.text('Cancel'));
    expect(tester.widget<ChoiceChip>(chip('No clock')).selected, isTrue);
  });

  testWidgets('what was chosen in an earlier version still counts', (tester) async {
    final key = PreferenceKey.playTime.storageKey;
    for (final (stored, control) in const [
      ('none', null),
      ('1+0', TimeControl(1, 0)),
      ('3+2', TimeControl(3, 2)),
      ('5+0', TimeControl(5, 0)),
      ('10+0', TimeControl(10, 0)),
      ('15+10', TimeControl(15, 10)),
      ('30+0', TimeControl(30, 0)),
      ('180+60', TimeControl(180, 60)),
      // Nobody can choose these.
      ('0+5', null),
      ('181+0', null),
      ('5+61', null),
      ('5', null),
      ('-5+0', null),
      ('a quarter of an hour', null),
    ]) {
      storePreferences({key: stored});
      await tester.startApp();
      expect(tester.container().read(timeControlProvider), control, reason: stored);
    }
  });
}

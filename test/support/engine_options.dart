import 'dart:io' show ProcessException;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/engine/engine_device.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/engine/tablebases.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/storage/places.dart';

import 'app.dart';
import 'engine.dart';

/// A computer on which the user can choose folders and programs, and what is there.
class FakeComputer {
  static const device = EngineDevice(name: 'this computer', processors: 8, isUnrestricted: true);

  /// What the user chooses next.
  String? folder = r'D:\Chess\Endings with three, four and five pieces';
  String? program = r'D:\Chess\Engines\some-engine-17.1-windows-x64.exe';

  /// What is in the folder.
  Tablebases tablebases = const UsableTablebases(path: '', count: 145, pieces: 5);

  /// What the program does when it is started. Null if it does not start.
  FakeEngine Function()? start = () => FakeEngine(name: 'Some engine 17.1', options: const []);

  /// The program that was started last.
  FakeEngine? running;

  List<Override> get overrides => [
    chooseFolderProvider.overrideWithValue(() async => folder),
    chooseProgramProvider.overrideWithValue(() async => program),
    tablebasesProvider.overrideWith(
      (ref) async => ref.watch(tablebaseFolderProvider) == null ? null : tablebases,
    ),
    programConnectorProvider.overrideWithValue(
      (path) async => running = (start ?? (throw ProcessException(path, const [])))(),
    ),
  ];

  /// Lets the program pass the check that it is an engine.
  void answer() => running!
    ..report(4, ['cp -20 pv e7e5'])
    ..finish('e7e5');
}

/// Visits the page about the engine in every state that it can have on a computer.
Future<void> onEngineOptions(
  WidgetTester tester,
  Size screen,
  Future<void> Function(String name) check,
) async {
  final computer = FakeComputer();
  await tester.startApp(screen: screen, device: FakeComputer.device, overrides: computer.overrides);
  await tester.openAt(EngineOptions.path);
  final list = find.byType(Scrollable).last;
  Future<void> show(String name, [Finder? place]) async {
    if (place != null) await tester.scrollTo(place, list);
    await check('settings, engine, $name');
  }

  Future<void> tap(String label) async {
    await tester.scrollTo(find.text(label), list);
    await tester.tapAndSettle(find.text(label));
  }

  await show('nothing chosen', find.text('Choose an engine'));
  await tap('Choose a folder');
  await show('tablebases', find.text('Another folder'));
  for (final problem in TablebaseProblem.values) {
    computer.tablebases = UnusableTablebases(problem, file: 'KRPPvKRP.rtbw');
    // It looks into the folder again.
    tester.container().invalidate(tablebasesProvider);
    await tester.pumpAndSettle();
    await show('tablebases, ${problem.name}', find.text('Check again'));
  }

  await tap('Choose an engine');
  await show('checking an engine', find.text('Cancel'));
  computer.answer();
  await tester.pumpAndSettle();
  await show('an engine', find.text('Another engine'));
  await tester.openBoard();
  await tester.container().read(engineIsOnProvider.notifier).select(true);
  await tester.pumpAndSettle();
  computer.running!.report(24, ['cp 31 pv e2e4 e7e5']);
  await tester.pumpAndSettle();
  await check('board, with an engine of the user');
  await tester.container().read(engineIsOnProvider.notifier).select(false);
  await tester.openAt(EngineOptions.path);
  computer.start = null;
  await tap('Another engine');
  await show('no program', find.text('Another engine'));
  computer.start = () => FakeEngine()..die();
  await tap('Another engine');
  await show('no engine', find.text('Another engine'));
  computer.start = FakeEngine.new;
  await tap('Another engine');
  computer.running!.finish();
  await tester.pumpAndSettle();
  await show('an engine that talks nonsense', find.text('Another engine'));

  final troubles = tester.container().read(engineTroublesProvider.notifier);
  EngineTrouble.values.forEach(troubles.add);
  await tester.pumpAndSettle();
  await show('an engine that failed', find.text('Another engine'));
  await show('not enough memory', find.textContaining('not enough memory'));

  // Everywhere else a message says it.
  EngineTrouble.values.forEach(troubles.remove);
  await tester.openBoard();
  for (final trouble in EngineTrouble.values) {
    troubles.add(trouble);
    await tester.pumpAndSettle();
    await check('message about the engine, ${trouble.name}');
  }
}

extension ScrollTo on WidgetTester {
  /// Brings [place] into the middle of the [list], or as near to it as it can get.
  Future<void> scrollTo(Finder place, Finder list) async {
    if (place.evaluate().isEmpty) {
      // It may be above what is in sight.
      state<ScrollableState>(list).position.jumpTo(0);
      await pump();
      await scrollUntilVisible(place, 200, scrollable: list);
    }
    await Scrollable.ensureVisible(element(place.first), alignment: 0.5);
    await pumpAndSettle();
  }
}

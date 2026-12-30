// What the user can choose for the engine. test/engine/ has the tests of what the engine does with it.
import 'package:dartchess/dartchess.dart' show Side;
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:rooklab/engine/engine_limit.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/engine_troubles.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/engine/tablebases.dart';
import 'package:rooklab/features/play/game_setup.dart';
import 'package:rooklab/features/play/help.dart';
import 'package:rooklab/features/play/play_controller.dart';
import 'package:rooklab/features/settings/engine_options.dart';
import 'package:rooklab/library/report_kind.dart';
import 'package:rooklab/notation/evaluation_bar.dart';
import 'package:rooklab/storage/places.dart';
import 'package:rooklab/storage/preferences.dart';

import '../support/app.dart';
import '../support/engine.dart';
import '../support/engine_options.dart';

/// Stands in for the dialogs of the system.
class _FakeSelector extends FileSelectorPlatform {
  List<XTypeGroup>? asked;

  @override
  Future<String?> getDirectoryPath({String? initialDirectory, String? confirmButtonText}) async =>
      'D:/tablebases';

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async {
    asked = acceptedTypeGroups;
    return XFile('D:/engine.exe');
  }
}

void main() {
  final list = find.byType(Scrollable).last;

  /// The title of a setting, which can have its value behind it.
  Finder title(String text, [String? value]) =>
      value == null ? find.textContaining(RegExp('^$text(  |\$)')) : find.text('$text  $value');

  /// The slider below this title.
  Finder slider(String text) => find.descendant(
    of: find.ancestor(
      of: title(text),
      matching: find.byWidgetPredicate(
        (widget) => '${widget.runtimeType}'.startsWith('StepSlider'),
      ),
    ),
    matching: find.byType(Slider),
  );

  group('in the settings', () {
    Future<void> open(WidgetTester tester) async {
      await tester.startApp();
      await tester.openAt('/settings/engine');
    }

    testWidgets('a deep report can be the usual one', (tester) async {
      await open(tester);
      await tester.scrollTo(title('Reports on games'), list);
      expect(title('Reports on games', 'Depth 16'), findsOneWidget);
      await tester.tapAndSettle(find.text('Deep'));
      expect(title('Reports on games', 'Depth 20'), findsOneWidget);
      expect(tester.container().read(reportKindProvider), ReportKind.deep);
    });

    testWidgets('there is no share of the processor to choose while saving power', (tester) async {
      await open(tester);
      await tester.scrollTo(find.text('Save power'), list);
      expect(find.text('Half'), findsOneWidget);
      await tester.tapAndSettle(find.text('Save power'));
      expect(tester.container().read(engineSizeProvider).threads, 1);
      expect(find.text('Half'), findsNothing);
      await tester.tapAndSettle(find.text('Save power'));
      expect(find.text('Half'), findsOneWidget);

      // And none if somebody knows the exact number.
      await tester.container().read(engineThreadsProvider.notifier).select(3);
      await tester.pumpAndSettle();
      expect(find.text('Half'), findsNothing);
    });

    testWidgets('one more page has the rest', (tester) async {
      await open(tester);
      await tester.scrollTo(find.text('Advanced'), list);
      await tester.tapAndSettle(find.text('Advanced'));
      expect(find.byType(EngineOptions), findsOneWidget);
      await tester.tapAndSettle(find.byType(BackButton));
      expect(find.text('Advanced').hitTestable(), findsOneWidget);
      expect(find.byType(EngineOptions), findsNothing);
    });
  });

  group('on the page with the rest', () {
    late FakeComputer computer;

    Future<void> open(WidgetTester tester, {Map<PreferenceKey, String> settings = const {}}) async {
      storePreferences({
        for (final MapEntry(:key, :value) in settings.entries) key.storageKey: value,
      });
      await tester.startApp(screen: Screens.desktop, overrides: computer.overrides);
      await tester.openAt(EngineOptions.path);
    }

    setUp(() => computer = FakeComputer());

    testWidgets('each kind of report has a limit of its own', variant: windows, (tester) async {
      await open(tester);
      EngineLimit limitOf(ReportKind kind) => tester.container().read(kind.limitProvider);
      await tester.tapAndSettle(find.text('Time').first);
      expect(limitOf(ReportKind.quick), const EngineLimit(time: Duration(milliseconds: 500)));
      expect(find.text('0.5 seconds for each position'), findsOneWidget);
      await tester.tapAndSettle(find.text('Nodes').last);
      expect(limitOf(ReportKind.deep), const EngineLimit(nodes: 5000000));
      expect(find.text('5,000,000 nodes'), findsOneWidget);

      await tester.drag(find.byType(Slider).first, const Offset(1000, 0));
      await tester.pumpAndSettle();
      final most = LimitKind.time.choices.last;
      expect(limitOf(ReportKind.quick), most);
      // Somebody who only looks at the others finds this again.
      await tester.tapAndSettle(find.text('Depth').first);
      expect(limitOf(ReportKind.quick), const EngineLimit(depth: 16));
      await tester.tapAndSettle(find.text('Time').first);
      expect(limitOf(ReportKind.quick), most);
    });

    testWidgets('a slider counts when it is let go', variant: windows, (tester) async {
      await open(tester);
      await tester.scrollTo(title('Threads'), list);
      expect(title('Threads', 'Automatic: 4'), findsOneWidget);
      int? threads() => tester.container().read(engineThreadsProvider);
      final Rect(:left, :right, :center) = tester.getRect(slider('Threads'));
      final finger = await tester.startGesture(Offset(left + 12, center.dy));
      await finger.moveTo(center);
      await finger.moveTo(Offset(right, center.dy));
      await tester.pump();
      expect(title('Threads', '8'), findsOneWidget);
      expect(threads(), isNull);
      await finger.up();
      await tester.pumpAndSettle();
      expect(threads(), 8);
      expect(tester.container().read(engineSizeProvider).threads, 8);
    });

    testWidgets('the sliders work with the keyboard', variant: windows, (tester) async {
      await open(tester);
      await tester.scrollTo(title('Limit of nodes'), list);
      expect(title('Limit of nodes', 'None'), findsOneWidget);
      int? nodes() => tester.container().read(engineNodesProvider);
      final knob = tester.element(slider('Limit of nodes'));
      bool isFocused() {
        var isInside = false;
        FocusManager.instance.primaryFocus?.context?.visitAncestorElements((parent) {
          isInside = parent == knob;
          return !isInside;
        });
        return isInside;
      }

      for (var i = 0; i < 40 && !isFocused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(nodes(), nodeCounts.last);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(nodes(), nodeCounts[nodeCounts.length - 2]);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(nodes(), nodeCounts.last);
    });

    testWidgets('with one thread there are none to choose', variant: windows, (tester) async {
      await open(tester);
      await tester.container().read(engineThreadsProvider.notifier).select(6);
      await tester.container().read(savesPowerProvider.notifier).select(true);
      await tester.pumpAndSettle();
      await tester.scrollTo(title('Threads'), list);
      expect(title('Threads', 'Automatic: 1'), findsOneWidget);
      expect(find.text('Just one while the app saves power'), findsOneWidget);
      expect(tester.widget<Slider>(slider('Threads')).onChanged, isNull);
      // What was chosen comes back later.
      expect(tester.container().read(engineThreadsProvider), 6);
    });

    testWidgets('says when there is not enough memory', variant: windows, (tester) async {
      await open(tester);
      await tester.scrollTo(title('Memory'), list);
      final automatic = tester.container().read(engineSizeProvider).ordinaryMemory;
      expect(title('Memory', 'Automatic: $automatic MB'), findsOneWidget);
      await tester.drag(slider('Memory'), const Offset(1000, 0));
      await tester.pumpAndSettle();
      expect(title('Memory', '4,096 MB'), findsOneWidget);
      expect(tester.container().read(engineSizeProvider).memory, 4096);

      final troubles = tester.container().read(engineTroublesProvider.notifier);
      troubles.add(EngineTrouble.memory);
      await tester.pumpAndSettle();
      expect(find.textContaining('not enough memory'), findsOneWidget);
      await tester.drag(slider('Memory'), const Offset(-1000, 0));
      await tester.pumpAndSettle();
      expect(find.textContaining('not enough memory'), findsNothing);
    });

    testWidgets('the engine can rest while the window is hidden', variant: windows, (tester) async {
      await open(tester);
      const label = 'Go on while the window is hidden';
      await tester.scrollTo(find.text(label), list);
      await tester.tapAndSettle(find.text(label));
      expect(tester.container().read(thinksWhileHiddenProvider), isFalse);
    });

    testWidgets('a folder with tablebases is looked into', variant: windows, (tester) async {
      await open(tester);
      await tester.scrollTo(find.text('Choose a folder'), list);
      final chosen = computer.folder!;
      computer.folder = null;
      await tester.tapAndSettle(find.text('Choose a folder'));
      expect(find.text('Choose a folder'), findsOneWidget);

      computer.folder = chosen;
      await tester.tapAndSettle(find.text('Choose a folder'));
      expect(find.text(chosen), findsOneWidget);
      expect(find.text('145 endings, with up to 5 pieces'), findsOneWidget);

      computer.tablebases = const UnusableTablebases(TablebaseProblem.empty);
      computer.folder = 'D:/empty';
      await tester.tapAndSettle(find.text('Another folder'));
      expect(find.textContaining('There are no Syzygy tablebases'), findsOneWidget);
      // Somebody has copied them in the meantime.
      computer.tablebases = const UsableTablebases(path: 'D:/empty', count: 1, pieces: 3);
      await tester.tapAndSettle(find.text('Check again'));
      expect(find.text('1 ending, with up to 3 pieces'), findsOneWidget);

      await tester.tapAndSettle(find.text('Remove'));
      expect(find.text('Choose a folder'), findsOneWidget);
      expect(tester.container().read(tablebaseFolderProvider), isNull);
    });

    testWidgets('an engine is tried before it is used', variant: windows, (tester) async {
      await open(tester);
      OwnEngine? chosen() => tester.container().read(ownEngineProvider);
      await tester.scrollTo(find.text('Choose an engine'), list);
      final program = computer.program!;
      computer.program = null;
      await tester.tapAndSettle(find.text('Choose an engine'));
      expect(computer.running, isNull);

      computer.program = program;
      await tester.tapAndSettle(find.text('Choose an engine'));
      expect(find.text('Talking to the engine…'), findsOneWidget);
      expect(chosen(), isNull);
      await tester.tapAndSettle(find.text('Cancel'));
      expect(computer.running!.isClosed, isTrue);
      expect(find.text('Choose an engine'), findsOneWidget);

      await tester.tapAndSettle(find.text('Choose an engine'));
      computer.answer();
      await tester.pumpAndSettle();
      expect(find.text('Some engine 17.1'), findsOneWidget);
      expect(find.text(program), findsOneWidget);
      expect(chosen()!.path, program);
      expect(computer.running!.isClosed, isTrue);

      // One that is none does not take the place of one that works.
      await tester.scrollTo(find.text('Another engine'), list);
      computer
        ..program = 'D:/calculator.exe'
        ..start = () => FakeEngine()..die();
      await tester.tapAndSettle(find.text('Another engine'));
      expect(find.textContaining('does not answer like a chess engine'), findsOneWidget);
      expect(chosen()!.path, program);
      computer.start = null;
      await tester.tapAndSettle(find.text('Another engine'));
      expect(find.text('This program cannot be started.'), findsOneWidget);

      await tester.tapAndSettle(find.text('Remove'));
      expect(chosen(), isNull);
      expect(find.text('Choose an engine'), findsOneWidget);
    });

    testWidgets('one that failed can be tried again', variant: windows, (tester) async {
      await open(tester, settings: {PreferenceKey.ownEngine: _someEngine('this computer')});
      tester.container().read(engineTroublesProvider.notifier).add(EngineTrouble.ownEngine);
      await tester.pumpAndSettle();
      await tester.scrollTo(find.text('Another engine'), list);
      const message = 'Some engine did not work, and Stockfish has taken over.';
      expect(find.text(message), findsOneWidget);
      await tester.tapAndSettle(find.text('Try again'));
      computer.answer();
      await tester.pumpAndSettle();
      expect(find.text(message), findsNothing);
      expect(tester.container().read(ownEngineInUseProvider), isNotNull);
    });

    testWidgets('one from another computer is not started', variant: windows, (tester) async {
      await open(tester, settings: {PreferenceKey.ownEngine: _someEngine('another')});
      await tester.scrollTo(find.text('Another engine'), list);
      expect(find.textContaining('You chose it on another computer'), findsOneWidget);
      expect(find.text('Try again'), findsNothing);
      await tester.openBoard();
      await tester.tapAndSettle(find.widgetWithText(OutlinedButton, 'Engine'));
      expect(computer.running, isNull);
      expect(engine.isSearching, isTrue);
      expect(find.text('Stockfish'), findsOneWidget);
    });
  });

  group('a game against the computer', () {
    /// Starts a game in which the engine helps the user.
    Future<void> start(WidgetTester tester) async {
      await tester.container().read(playEvaluationBarProvider.notifier).select(true);
      await tester.container().read(playEvaluationNumberProvider.notifier).select(true);
      await tester.openScreen('Play');
      tester
          .container()
          .read(playProvider.notifier)
          .start(
            const GameSetup(
              opponent: MaiaOpponent(1500),
              side: Side.white,
              timeControl: null,
              hasHelp: true,
            ),
            userName: 'Ada',
          );
      await tester.pumpAndSettle();
    }

    /// Stops the clock, because a test may not leave a timer behind.
    Future<void> end(WidgetTester tester) async {
      tester.container().read(playProvider.notifier).close();
      await tester.pumpAndSettle();
    }

    testWidgets('gets the same help, whatever is chosen here', variant: windows, (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await start(tester);
      final usual = engine.go;
      expect(usual, contains('movetime'));
      await end(tester);

      final computer = FakeComputer();
      storePreferences({
        for (final (key, value) in [
          (PreferenceKey.quickLimit, 'nodes 100000'),
          (PreferenceKey.deepLimit, 'movetime 60000'),
          (PreferenceKey.reportKind, 'deep'),
          (PreferenceKey.savesPower, 'on'),
          (PreferenceKey.engineNodes, '100000'),
          (PreferenceKey.engineThreads, '6'),
          (PreferenceKey.engineMemory, '1024'),
          (PreferenceKey.tablebaseFolder, 'D:/tablebases'),
          (PreferenceKey.ownEngine, _someEngine('this computer')),
        ])
          key.storageKey: value,
      });
      await tester.startApp(screen: Screens.desktop, overrides: computer.overrides);
      await start(tester);
      expect(engine.go, usual);
      expect(computer.running, isNull);
      // The tablebases are there, but not for this.
      final commands = engine.commands;
      expect(commands.where((it) => it.startsWith('setoption name SyzygyPath')), hasLength(1));
      expect(commands.lastWhere((it) => it.contains('SyzygyProbeLimit')), endsWith('value 0'));
      await end(tester);
    });

    testWidgets('is won when a tablebase says so', variant: windows, (tester) async {
      await tester.startApp(screen: Screens.desktop);
      await start(tester);
      engine
        ..report(14, ['cp 19987 pv e2e4'])
        ..finish();
      await tester.pumpAndSettle();
      expect(find.text('+−'), findsOneWidget);
      final bar = tester.widget<EvaluationBar>(find.byType(EvaluationBar));
      expect(bar.score!.winningChances, closeTo(1, 0.001));
      expect(find.textContaining('199'), findsNothing);

      // Whoever gives that away has made a blunder, and the game waits for them.
      await tester.tapMoves(['g2g4']);
      engine
        ..report(14, ['cp 0 pv e7e5'])
        ..finish('e7e5');
      await tester.pumpAndSettle();
      expect(find.text('1. g4 is a blunder'), findsOneWidget);
      await end(tester);
    });
  });

  testWidgets('a phone and a Mac have neither tablebases nor other engines', (tester) async {
    await tester.startApp(screen: Screens.tablet);
    await tester.openAt(EngineOptions.path);
    await tester.scrollTo(title('Memory'), list);
    expect(find.text('Tablebases'), findsNothing);
    expect(find.text('An engine of your own'), findsNothing);
    expect(find.text('Go on while the window is hidden'), findsNothing);
    // It must not run out of memory.
    await tester.drag(slider('Memory'), const Offset(1000, 0));
    await tester.pumpAndSettle();
    expect(title('Memory', '128 MB'), findsOneWidget);
  });

  testWidgets('the engine says on every page what it has to do without', variant: windows, (
    tester,
  ) async {
    await tester.startApp(screen: Screens.desktop);
    final troubles = tester.container().read(engineTroublesProvider.notifier);
    troubles.add(EngineTrouble.tablebases);
    await tester.pumpAndSettle();
    expect(find.textContaining('Your tablebases cannot be used'), findsOneWidget);
    await tester.tapAndSettle(find.widgetWithText(SnackBarAction, 'Settings'));
    expect(find.byType(EngineOptions), findsOneWidget);
    // Here it is said in its own place.
    troubles.add(EngineTrouble.memory);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);

    // Somebody who goes there in another way does not need the message any more either.
    await tester.openBoard();
    troubles
      ..remove(EngineTrouble.memory)
      ..add(EngineTrouble.memory);
    await tester.pumpAndSettle();
    expect(find.byType(SnackBar), findsOneWidget);
    await tester.openAt(EngineOptions.path);
    expect(find.byType(SnackBar), findsNothing);
  });

  test('folders and programs are chosen with the dialogs of the system', () async {
    final selector = _FakeSelector();
    final before = FileSelectorPlatform.instance;
    FileSelectorPlatform.instance = selector;
    addTearDown(() => FileSelectorPlatform.instance = before);
    final container = ProviderContainer.test();
    expect(await container.read(chooseFolderProvider)(), 'D:/tablebases');
    final choose = container.read(chooseProgramProvider);
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    expect(await choose(), 'D:/engine.exe');
    expect(selector.asked!.single.extensions, ['exe']);
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    await choose();
    expect(selector.asked, isEmpty);
  });
}

/// An engine that was chosen on a computer with this name.
String _someEngine(String computer) =>
    OwnEngine(path: 'D:/some.exe', name: 'Some engine', computer: computer).write();

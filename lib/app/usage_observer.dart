import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/app/error_log.dart';
import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/downloads/downloads.dart';
import 'package:rooklab/engine/engine_settings.dart';
import 'package:rooklab/engine/own_engine.dart';
import 'package:rooklab/features/board/analysis.dart';
import 'package:rooklab/library/game_analyser.dart';
import 'package:rooklab/maia/maia_player.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/log_line.dart';
import 'package:rooklab/statistics/statistics.dart';
import 'package:rooklab/updates/updates.dart';

/// Counts what happens in parts of the app that know nothing of the statistics, and writes it into the log.
///
/// It only hears of changes, and does not use what changes. So nothing runs or is loaded because of it.
final class UsageObserver extends ProviderObserver {
  UsageObserver(this._errors);

  final ErrorLog _errors;

  /// The games that were analysed since the app was started.
  final _analysed = <String>{};

  @override
  void didAddProvider(ProviderObserverContext context, Object? value) {
    _noteProgram(context, value);
    if (value is! Map<Download, DownloadStatus>) return;
    for (final MapEntry(key: download, value: status) in value.entries) {
      // Nothing was started yet, so this is from the last time.
      if (status case NotDownloaded(problem: _?) || Downloaded(problem: _?)) {
        _countEnd(context.container, download, status);
      }
    }
  }

  /// The engine and Maia are what needs most of the memory and the processor.
  void _noteProgram(ProviderObserverContext context, Object? value) {
    final ProviderObserverContext(:provider, :container) = context;
    if (value is! AsyncValue<Object?> || value.hasError && !value.isLoading) return;
    final LogLine line;
    if (provider == engineProvider) {
      if (value.isLoading) {
        line = LogLine.engineStart();
      } else {
        // The engine has started with it, so it is there.
        final (:threads, :memory, ordinaryMemory: _) = container.read(engineSizeProvider);
        line = LogLine.engineReady(threads: threads, memory: memory);
      }
    } else if (provider == maiaProvider) {
      line = value.isLoading ? LogLine.maiaStart() : LogLine.maiaReady();
    } else {
      return;
    }
    container.read(noteProvider)(line);
  }

  @override
  void didUpdateProvider(ProviderObserverContext context, Object? previousValue, Object? newValue) {
    final container = context.container;
    void count(Event event) => container.read(countProvider)(event);
    void note(LogLine line) => container.read(noteProvider)(line);
    _noteProgram(context, newValue);

    switch ((previousValue, newValue)) {
      case (final Map<Download, DownloadStatus> before, final Map<Download, DownloadStatus> now):
        for (final download in Download.values) {
          switch ((before[download], now[download]!)) {
            case (Downloading(:final received), final end):
              _countEnd(container, download, end, received: received);
            case (_, Downloading()):
              note(LogLine.downloadStart(download));
            case _:
          }
        }

      case (_, UpdateFailed(:final problem)):
        note(LogLine.updateFail(problem));
        count(Event.updateFail(problem));

      case (final UpdateStatus before, final UpdateStatus now):
        if (_stepOf(now) case final step? when step != _stepOf(before)) note(LogLine.update(step));

      case (final Analysis before, Analysis(:final evaluation, :final hasFailed)):
        if (before.evaluation == null && evaluation != null) count(Event.areaUse(Area.engine));
        if (hasFailed) _countFailedEngine(container);

      case (final AnalyserState before, final AnalyserState now):
        if (before.waiting.isEmpty != now.waiting.isEmpty) {
          note(
            now.waiting.isEmpty ? LogLine.analysisEnd() : LogLine.analysisStart(now.waiting.length),
          );
        }
        if (now.failed != null) return _countFailedEngine(container);
        final game = before.waiting.firstOrNull;
        if (game == null || game == now.waiting.firstOrNull) return;
        // The user may also have stopped it, or deleted the game. It can have an analysis from before then.
        if (before.done < before.total) return;
        // With a deep report after a quick one, it is still the same game.
        if (!_analysed.add(game)) return;
        final games = _analysed.length;
        if (Event.analysisMarks.contains(games)) count(Event.analysisFinish(games));
    }
  }

  @override
  void providerDidFail(ProviderObserverContext context, Object error, StackTrace stackTrace) {
    // The user did not want it, which is no failure.
    if (error is MissingDownload) return;
    // The troubles of another engine are not those of the app.
    if (context.provider.from == ownEngineStartProvider) return;
    if (!ErrorLog.isExpected(error)) _errors.add(error, stackTrace, during: 'in a provider');
    final part = context.provider == engineProvider
        ? Part.engine
        : context.provider == maiaProvider
        ? Part.maia
        : null;
    if (part != null) context.container.read(countProvider)(Event.fail(part));
  }

  /// Null if nobody has asked, or if it has failed.
  static UpdateStep? _stepOf(UpdateStatus status) => switch (status) {
    NotChecked() || UpdateFailed() => null,
    CheckingForUpdate() => UpdateStep.asked,
    UpToDate() => UpdateStep.none,
    UpdateByHand() => UpdateStep.byHand,
    UpdateAvailable() => UpdateStep.found,
    UpdateArriving() => UpdateStep.arriving,
    UpdatePreparing() => UpdateStep.preparing,
    UpdateReady(:final isInstalling) => isInstalling ? UpdateStep.installing : UpdateStep.ready,
  };

  static void _countEnd(
    ProviderContainer container,
    Download download,
    DownloadStatus end, {
    int? received,
  }) {
    final (count, note) = (container.read(countProvider), container.read(noteProvider));
    final DownloadProblem? problem;
    switch (end) {
      case Downloading() || BuiltIn():
        return;
      case Downloaded(isOlder: false):
        note(LogLine.downloadEnd(download));
        return count(Event.downloadFinish(download, DownloadOutcome.done));
      case NotDownloaded(problem: final why) || Downloaded(problem: final why):
        problem = why;
    }
    note(
      problem == null
          ? LogLine.downloadCancel(download)
          : LogLine.downloadFail(download, problem, received: received),
    );
    count(
      Event.downloadFinish(
        download,
        problem == null ? DownloadOutcome.cancelled : DownloadOutcome.failed,
      ),
    );
    if (problem != null) count(Event.downloadFail(problem));
  }

  /// Without the download it cannot work either, but that is not its fault.
  static void _countFailedEngine(ProviderContainer container) {
    if (container.read(downloadsProvider)[Download.stockfish]!.isReady) {
      container.read(countProvider)(Event.fail(Part.engine));
    }
  }
}

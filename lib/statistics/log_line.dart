import 'package:rooklab/downloads/download.dart';
import 'package:rooklab/downloads/download_store.dart';
import 'package:rooklab/statistics/names.dart';
import 'package:rooklab/updates/update_installer.dart';

/// How much a line in the log matters.
enum LogLevel {
  info(9),
  warn(13),
  error(17),
  fatal(21);

  const LogLevel(this.number);

  /// As OpenTelemetry has it, which is how PostHog takes a log.
  final int number;

  /// Whether the log is sent because of it. Nobody has to read it as long as all is well.
  bool get isTrouble => number >= warn.number;
}

/// Everything that the app writes into its log by itself. STATISTICS.md says what each is for, and a test keeps the two
/// the same. The pages, the events and the errors are in the log as well.
enum LineKind {
  appStart('the app has started', {Fact.milliseconds}),
  slowStart('the app took long to start', {Fact.milliseconds}, LogLevel.warn),
  appHide('the app is out of sight'),
  appShow('the app is in sight again'),
  freeze('the app stood still', {Fact.buildMilliseconds, Fact.drawMilliseconds}, LogLevel.warn),
  lowMemory('the system is short of memory'),
  engineStart('the engine is asked for'),
  engineReady('the engine has started', {Fact.threads, Fact.megabytes}),
  maiaStart('Maia is asked for'),
  maiaReady('Maia has started'),
  analysisStart('the analysis of games begins', {Fact.games}),
  analysisEnd('the analysis of games has ended'),
  downloadStart('a download begins', {Fact.download}),
  downloadEnd('a download is there', {Fact.download}),
  downloadCancel('a download was stopped', {Fact.download}),
  downloadFail('a download has failed', {
    Fact.download,
    Fact.problem,
    Fact.megabytes,
  }, LogLevel.warn),
  interruption('the connection was lost in a file, which goes on'),
  update('a new version of the app', {Fact.step}),
  updateFail('a new version could not be had', {Fact.problem}, LogLevel.warn),
  siteAnswer('a site has answered', {Fact.site, Fact.status, Fact.milliseconds}),
  siteRefusal('a site did not want to answer', {
    Fact.site,
    Fact.status,
    Fact.milliseconds,
  }, LogLevel.warn),
  siteSilence('a site has not answered', {Fact.site, Fact.milliseconds});

  const LineKind(this.words, [this.facts = const {}, this.level = LogLevel.info]);

  final String words;
  final Set<Fact> facts;
  final LogLevel level;
}

/// What a line can say besides its words.
enum Fact {
  buildMilliseconds,
  download,
  drawMilliseconds,
  games,
  megabytes,
  milliseconds,
  problem,
  site,
  status,
  step,
  threads;

  String get key => inSnakeCase(name);

  /// All that it can be. Null for a number.
  Set<String>? get allowed => switch (this) {
    download => namesOf(Download.values),
    problem => {...namesOf(DownloadProblem.values), ...namesOf(UpdateProblem.values)},
    site => namesOf(WebSite.values),
    step => namesOf(UpdateStep.values),
    buildMilliseconds ||
    drawMilliseconds ||
    games ||
    megabytes ||
    milliseconds ||
    status ||
    threads => null,
  };
}

/// Who was asked for something.
enum WebSite {
  lichess(['lichess.org', 'lichess1.org']),
  chessCom(['chess.com', 'chesscomfiles.com']),
  github(['github.com', 'githubusercontent.com']),
  rooklab(['rooklab.mansour.co.nz']),
  other([]);

  const WebSite(this._hosts);

  final List<String> _hosts;

  static WebSite of(Uri address) => values.firstWhere(
    (site) => site._hosts.any((host) => address.host == host || address.host.endsWith('.$host')),
    orElse: () => other,
  );
}

/// How far a new version of the app has got.
enum UpdateStep { asked, none, found, byHand, arriving, preparing, ready, installing }

/// A line in the log.
///
/// As with an event, there is a constructor for each, and none of them takes a text. **That must stay so.** It is how we
/// know that no name, game, file or address ever gets into the log.
final class LogLine {
  /// The app has shown its first page after this [time].
  LogLine.start(Duration time)
    : this._(time < longStart ? LineKind.appStart : LineKind.slowStart, {
        Fact.milliseconds: time.inMilliseconds,
      });

  LogLine.hide() : this._(LineKind.appHide);

  LogLine.show() : this._(LineKind.appShow);

  /// It took this long to [build] a page, and to [draw] it. Meanwhile nothing moved.
  LogLine.freeze({required Duration build, required Duration draw})
    : this._(LineKind.freeze, {
        Fact.buildMilliseconds: build.inMilliseconds,
        Fact.drawMilliseconds: draw.inMilliseconds,
      });

  LogLine.lowMemory() : this._(LineKind.lowMemory);

  LogLine.engineStart() : this._(LineKind.engineStart);

  /// It has this many [threads], and [memory] in megabytes.
  LogLine.engineReady({required int threads, required int memory})
    : this._(LineKind.engineReady, {Fact.threads: threads, Fact.megabytes: memory});

  LogLine.maiaStart() : this._(LineKind.maiaStart);

  LogLine.maiaReady() : this._(LineKind.maiaReady);

  /// So many [games] are waiting for it.
  LogLine.analysisStart(int games) : this._(LineKind.analysisStart, {Fact.games: games});

  LogLine.analysisEnd() : this._(LineKind.analysisEnd);

  LogLine.downloadStart(Download download)
    : this._(LineKind.downloadStart, {Fact.download: nameOf(download)});

  LogLine.downloadEnd(Download download)
    : this._(LineKind.downloadEnd, {Fact.download: nameOf(download)});

  LogLine.downloadCancel(Download download)
    : this._(LineKind.downloadCancel, {Fact.download: nameOf(download)});

  /// So many bytes were [received] until then. Null if nobody knows.
  LogLine.downloadFail(Download download, DownloadProblem problem, {int? received})
    : this._(LineKind.downloadFail, {
        Fact.download: nameOf(download),
        Fact.problem: nameOf(problem),
        if (received != null) Fact.megabytes: received ~/ 1000000,
      });

  LogLine.interruption() : this._(LineKind.interruption);

  LogLine.update(UpdateStep step) : this._(LineKind.update, {Fact.step: nameOf(step)});

  LogLine.updateFail(UpdateProblem problem)
    : this._(LineKind.updateFail, {Fact.problem: nameOf(problem)});

  /// The site at this [address] has answered with a [status], as HTTP has them. Null if there was no answer.
  LogLine.site(Uri address, {required int? status, required Duration time})
    : this._(
        switch (status) {
          null => LineKind.siteSilence,
          // There is no such player.
          >= 200 && < 400 || 404 || 410 => LineKind.siteAnswer,
          _ => LineKind.siteRefusal,
        },
        {
          Fact.site: nameOf(WebSite.of(address)),
          Fact.status: ?status,
          Fact.milliseconds: time.inMilliseconds,
        },
      );

  LogLine._(this.kind, [this._facts = const {}])
    : assert(
        _facts.entries.every(
          (it) =>
              kind.facts.contains(it.key) &&
              (it.key.allowed?.contains(it.value) ?? it.value is int),
        ),
        'STATISTICS.md does not allow $_facts for ${kind.name}',
      );

  /// Whoever waits longer for the first page believes that the app does not work.
  static const longStart = Duration(seconds: 10);

  /// The app does not seem to work if nothing moves for this long.
  static const longFreeze = Duration(seconds: 1);

  final LineKind kind;
  final Map<Fact, Object> _facts;

  Map<String, Object> get facts => {
    for (final MapEntry(:key, :value) in _facts.entries) key.key: value,
  };
}

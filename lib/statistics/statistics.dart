import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/outbox.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/saved_text.dart';
import 'package:rooklab/storage/usage.dart';

/// Whether RookLab may count what the user does with it.
sealed class Consent {
  const Consent();
}

/// This build has nowhere to send anything, so there is nothing to ask for either.
final class NoStatistics extends Consent {
  const NoStatistics();
}

final class NotAsked extends Consent {
  const NotAsked();
}

final class Refused extends Consent {
  const Refused();
}

final class Allowed extends Consent {
  const Allowed(this.id);

  /// A random number that was made when the user agreed. It is only there to tell apart what different people
  /// do. Nobody can find out from it who they are.
  final String id;
}

/// What holds until the user says yes or no. This is the only place that decides it.
///
/// Nothing is counted then, and they are asked once. With [Refused] they would never be asked, but could
/// still agree in the settings.
const Consent consentWithoutAnswer = NotAsked();

/// Where the answer, the identifier and what waits to be sent are kept.
///
/// Overridden in `loadApp`, because it has to be read before the first frame.
final savedStatisticsProvider = Provider<SavedText>(
  (ref) => throw StateError('savedStatisticsProvider has no value until loadApp() overrides it.'),
);

/// The version of the app, which goes with everything that is sent. Overridden in `loadApp`.
final countedVersionProvider = Provider<String>(
  (ref) => throw StateError('countedVersionProvider has no value until loadApp() overrides it.'),
);

final statisticsProvider = NotifierProvider<Statistics, Consent>(Statistics.new);

/// Counts an [Event] if the user has agreed to that. It cannot fail, and nobody has to wait for it.
final countProvider = Provider<void Function(Event event)>(
  (ref) => ref.watch(statisticsProvider.notifier).count,
);

/// What the user has said to being counted, and the counting itself.
class Statistics extends Notifier<Consent> {
  /// Only there if the user has agreed.
  Outbox? _outbox;

  /// What need not be said again in this visit.
  final _told = <String>{};

  // These are never kept nor sent, except that somebody who agrees tells how far they had come by then.
  Area? _lastArea;
  bool _hasOpenedReport = false;
  bool _hasPractised = false;
  bool _wasOfUse = false;

  /// Whether the user has got something out of the app since it was started. That is the time to ask.
  bool get wasOfUse => _wasOfUse;

  @override
  Consent build() {
    if (ref.watch(statisticsTargetProvider) == null) return const NoStatistics();
    ref.onDispose(stop);
    switch (_read(ref.watch(savedStatisticsProvider).initial)) {
      case {'answer': 'yes', 'id': final String id, 'waiting': final List<Object?> waiting}:
        _outbox = _outboxFor(id, waiting.whereType<Message>());
        return Allowed(id);
      case {'answer': 'no'}:
        return const Refused();
      default:
        return consentWithoutAnswer;
    }
  }

  static Object? _read(String? text) {
    try {
      return text == null ? null : jsonDecode(text);
    } on FormatException {
      // Without an answer that can be read, there is none.
      return null;
    }
  }

  Outbox _outboxFor(String id, [Iterable<Message> messages = const []]) {
    late final Outbox outbox;
    return outbox = Outbox(
      _postHog,
      messages: messages,
      onChanged: () => _save({'answer': 'yes', 'id': id, 'waiting': outbox.messages}),
    );
  }

  PostHog get _postHog => PostHog(
    ref.read(statisticsTargetProvider)!,
    version: ref.read(countedVersionProvider),
    send: ref.read(sendJsonProvider),
  );

  void _save(Map<String, Object> answer) =>
      ref.read(savedStatisticsProvider).save(() => jsonEncode({'version': 1, ...answer}));

  void count(Event event) {
    _lastArea = event.area ?? _lastArea;
    _hasOpenedReport |= event.kind == EventKind.reportOpen;
    _hasPractised |= event.kind == EventKind.practiceStart;
    _wasOfUse |= event.isOfUse;
    if ((state, _outbox) case (Allowed(:final id), final outbox?)) {
      if (event.kind.isOncePerVisit && !_told.add('$event')) return;
      outbox.add(_postHog.write(event, id: id));
    }
  }

  /// The user agrees, in the settings or because they were asked.
  void allow({required bool isInSettings}) {
    if (state is NoStatistics || state is Allowed) return;
    final id = newId();
    _outbox = _outboxFor(id);
    state = Allowed(id);
    final usage = readUsage(ref.read(databaseProvider));
    count(
      Event.statisticsAllow(
        after: isInSettings ? null : _lastArea,
        progress: _progressOf(usage),
        days: clock.now().difference(usage.since ?? clock.now()).inDays,
      ),
    );
    startVisit();
  }

  Progress _progressOf(Usage usage) {
    if (usage.hasPractised || _hasPractised) return Progress.practice;
    if (_hasOpenedReport) return Progress.report;
    if (usage.hasAnalysis) return Progress.analysis;
    return usage.hasGames ? Progress.games : Progress.nothing;
  }

  /// The user does not agree, or no longer. Forgets the identifier and what still waits to be sent.
  void refuse() {
    if (state is NoStatistics) return;
    stop();
    _outbox = null;
    state = const Refused();
    _save({'answer': 'no'});
  }

  /// The user has opened the app, or comes back to it after a long time.
  void startVisit() {
    _told.clear();
    count(Event.visitStart());
  }

  /// The user turns to something else.
  void hurry() => _outbox?.hurry();

  /// Nothing more is sent until the app is started again.
  void stop() => _outbox?.close();
}

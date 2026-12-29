import 'dart:convert';

import 'package:clock/clock.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rooklab/online/web.dart';
import 'package:rooklab/statistics/event.dart';
import 'package:rooklab/statistics/outbox.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/storage/database.dart';
import 'package:rooklab/storage/first_use.dart';
import 'package:rooklab/storage/new_id.dart';
import 'package:rooklab/storage/preferences.dart';
import 'package:rooklab/storage/saved_text.dart';
import 'package:rooklab/storage/setting.dart';

/// Whether RookLab counts what the user does. Nobody is asked, but they can switch it off in the settings.
final countsUseProvider = SettingProvider<bool>(
  () => Setting(PreferenceKey.countsUse, choices: const {'on': true, 'off': false}, fallback: true),
);

/// Where the number of this device and what waits to be sent are kept.
///
/// Overridden in `loadApp`, because it has to be read before the first frame.
final savedStatisticsProvider = Provider<SavedText>(
  (ref) => throw StateError('savedStatisticsProvider has no value until loadApp() overrides it.'),
);

/// The version of the app, which goes with everything that is sent. Overridden in `loadApp`.
final countedVersionProvider = Provider<String>(
  (ref) => throw StateError('countedVersionProvider has no value until loadApp() overrides it.'),
);

/// A random number for this device. It is only there to tell apart what different people do. Nobody can find
/// out from it who they are.
///
/// Null if nothing is counted: the user has switched it off, or this build has nowhere to send it.
final statisticsProvider = NotifierProvider<Statistics, String?>(Statistics.new);

/// Counts an [Event], unless the user has switched that off. It cannot fail, and nobody has to wait for it.
final countProvider = Provider<void Function(Event event)>(
  (ref) => ref.watch(statisticsProvider.notifier).count,
);

class Statistics extends Notifier<String?> {
  /// Only there if something is counted.
  Outbox? _outbox;

  /// Since when the user has had the app.
  DateTime? _since;

  /// What need not be said again in this visit.
  final _told = <String>{};

  @override
  String? build() {
    if (ref.watch(statisticsTargetProvider) == null) return null;
    ref
      ..onDispose(stop)
      ..listen(countsUseProvider, (_, isOn) => state = isOn ? _begin() : _forget());
    final saved = _read(ref.watch(savedStatisticsProvider).initial);
    if (!ref.read(countsUseProvider)) return saved == null ? null : _forget();
    return switch (saved) {
      {'id': final String id, 'since': final int since, 'waiting': final List<Object?> waiting} =>
        _open(id, DateTime.fromMillisecondsSinceEpoch(since), waiting.whereType<Message>()),
      _ => _begin(),
    };
  }

  static Object? _read(String? text) {
    try {
      return text == null ? null : jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  /// Nothing connects the new number with one that was here before.
  String _begin() => _open(newId(), readFirstUse(ref.read(databaseProvider)) ?? clock.now());

  String _open(String id, DateTime since, [Iterable<Message> messages = const []]) {
    late final Outbox outbox;
    _outbox = outbox = Outbox(
      _postHog,
      messages: messages,
      onChanged: () => _save(
        () => jsonEncode({
          'version': 1,
          'id': id,
          'since': since.millisecondsSinceEpoch,
          'waiting': outbox.messages,
        }),
      ),
    );
    _since = since;
    return id;
  }

  /// Leaves neither the number nor what still waits to be sent.
  String? _forget() {
    stop();
    _outbox = _since = null;
    _save(() => '');
    return null;
  }

  void _save(String Function() text) => ref.read(savedStatisticsProvider).save(text);

  PostHog get _postHog => PostHog(
    ref.read(statisticsTargetProvider)!,
    version: ref.read(countedVersionProvider),
    send: ref.read(sendJsonProvider),
  );

  void count(Event event) {
    if ((state, _outbox) case (final id?, final outbox?)) {
      if (event.kind.isOncePerVisit && !_told.add('$event')) return;
      outbox.add(_postHog.write(event, id: id));
    }
  }

  /// The user has opened the app, comes back to it after a long time, or has just switched this on.
  void startVisit() {
    _told.clear();
    if (_since case final since?) {
      count(Event.visitStart(days: clock.now().difference(since).inDays));
    }
  }

  /// The user turns to something else.
  void hurry() => _outbox?.hurry();

  /// Nothing more is sent until the app is started again.
  void stop() => _outbox?.close();
}

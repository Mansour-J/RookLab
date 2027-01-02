import 'dart:async';
import 'dart:math' as math;

import 'package:clock/clock.dart';
import 'package:rooklab/statistics/post_hog.dart';
import 'package:rooklab/storage/new_id.dart';

/// Events that PostHog does not have yet, or parts of the log.
///
/// They are sent in the background, and nobody hears of it. If there is no connection, or PostHog cannot take
/// them, it is tried again later. An outbox belongs to one identifier. After [close], whatever is still going
/// on has no effect.
class Outbox {
  Outbox(
    this._deliver, {
    Iterable<Message> messages = const [],
    this._most = maxMessages,
    required this._onChanged,
  }) : _messages = [...messages] {
    if (_messages.isNotEmpty) _sendIn(_shortPause);
  }

  /// There may be no connection for long. More than this says little that is new.
  static const maxMessages = 200;

  /// The same for parts of the log, which are longer.
  static const maxLogs = 20;
  static const maxAge = Duration(days: 14);

  /// Long enough for several events to go together.
  static const _shortPause = Duration(seconds: 10);
  static const _maxTogether = 50;

  /// After the first failure. It doubles with each one that follows.
  static const _firstPause = Duration(minutes: 1);
  static const _longestPause = Duration(hours: 1);

  final Future<Delivery> Function(
    List<Message> messages, {
    required String request,
    required int attempt,
  })
  _deliver;
  final int _most;

  /// Called when there is something else to keep.
  final void Function() _onChanged;

  /// The oldest first.
  final List<Message> _messages;
  final _random = math.Random();

  /// What was sent, until it is clear what has become of all of it.
  _Request? _request;

  /// Runs until the next attempt.
  Timer? _timer;
  bool _isSending = false;
  bool _isClosed = false;

  List<Message> get messages => List.unmodifiable(_messages);

  void add(Message message) {
    _messages.add(message);
    if (_messages.length > _most) _messages.removeAt(0);
    _onChanged();
    _sendIn(_shortPause);
  }

  /// Sends what there is now, because the app may not go on for long. If that has just failed, it has to wait
  /// all the same.
  void hurry() {
    if (_timer == null || _request != null) return;
    _timer!.cancel();
    unawaited(_send());
  }

  void close() {
    _isClosed = true;
    _timer?.cancel();
  }

  void _sendIn(Duration pause) {
    if (_isClosed || _isSending || _timer != null) return;
    _timer = Timer(pause, () => unawaited(_send()));
  }

  Future<void> _send() async {
    _timer = null;
    _isSending = true;
    while (true) {
      final request = _nextRequest();
      if (request == null) break;
      final (:again, :pause) = await _deliver(
        request.messages,
        request: request.id,
        attempt: ++request.attempts,
      );
      if (_isClosed) return;
      _messages.removeWhere((it) => request.messages.contains(it) && !again.contains(it));
      _onChanged();
      request.messages = [...again];
      if (again.isEmpty) continue;
      _isSending = false;
      return _sendIn(_pauseAfter(request.attempts, atLeast: pause));
    }
    _isSending = false;
  }

  /// What is left of the last request, or a new one. Null if there is nothing to send.
  _Request? _nextRequest() {
    final now = clock.now();
    _messages.removeWhere((it) {
      final time = DateTime.tryParse('${it['timestamp']}');
      return time == null || now.difference(time) > maxAge;
    });
    _request?.messages.removeWhere((it) => !_messages.contains(it));
    if (_request?.messages.isNotEmpty ?? false) return _request;
    return _request = _messages.isEmpty
        ? null
        : _Request(newUuid(now), _messages.take(_maxTogether).toList());
  }

  /// Not the same for everybody, or they would all come back at once.
  Duration _pauseAfter(int attempts, {Duration? atLeast}) {
    final doubled = _firstPause * math.pow(2, math.min(attempts - 1, 10));
    final longest = doubled < _longestPause ? doubled : _longestPause;
    final pause = longest * (1 - _random.nextDouble() / 2);
    return atLeast != null && atLeast > pause ? atLeast : pause;
  }
}

/// PostHog wants to know when something is not sent for the first time.
class _Request {
  _Request(this.id, this.messages);

  final String id;
  List<Message> messages;
  int attempts = 0;
}

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;

import 'ai_answer.dart';
import 'ai_client.dart';

/// An answer that Google makes in the background and keeps until the app gets it, so a lost
/// connection or a hidden app does not lose it. The model is asked once.
///
/// Whatever happens, Google is then asked to delete its record.
class BackgroundAnswer {
  BackgroundAnswer(
    this._http,
    this._url, {
    required this._key,
    required this._now,
    this._cancel,
  });

  static const _pause = Duration(seconds: 5);

  /// The id comes in a second. Without this limit a silent connection would take all the time.
  static const _idTimeLimit = Duration(minutes: 2);

  /// A connection that has died while the app was hidden must not take the whole [_timeToReturn].
  static const _questionTimeLimit = Duration(seconds: 10);

  /// The least time to get the answer after the app is shown again: the network is not there at once.
  static const _timeToReturn = Duration(seconds: 30);

  final http.Client _http;
  final String _url;
  final String _key;
  final DateTime Function() _now;
  final Future<void>? _cancel;

  bool _isCancelled = false;
  late DateTime _deadline;

  /// Ends the pause before the next question.
  var _next = Completer<void>();

  /// Sends [body]. May be called once. Throws an [AiException] and nothing else.
  Future<Completion> get(Map<String, Object> body, Duration timeLimit) async {
    final cancelled = Completer<Never>();
    // Nobody listens yet while the next line waits.
    cancelled.future.ignore();
    unawaited(
      _cancel?.then((_) {
        _isCancelled = true;
        _wake();
        cancelled.completeError(const AiException(AiFailure.cancelled));
      }),
    );
    // Lets a cancel that has already happened stop the request before anything is sent.
    await Future<void>.value();
    _deadline = _now().add(timeLimit);
    // The screen does not wait until the record is deleted.
    return Future.any([cancelled.future, if (!_isCancelled) _make(body)]);
  }

  Future<Completion> _make(Map<String, Object> body) async {
    final lifecycle = AppLifecycleListener(onShow: _onShow);
    try {
      var interaction = await _create(body);
      final path = '/${Uri.encodeComponent(interaction.id)}';
      try {
        interaction = await _wait(interaction, path);
      } finally {
        unawaited(_delete(path, isInProgress: interaction.isInProgress));
      }
      return _completionOf(interaction);
    } finally {
      lifecycle.dispose();
    }
  }

  /// Not stopped by a cancel: without the id the record cannot be deleted.
  Future<Interaction> _create(Map<String, Object> body) async {
    try {
      return parseInteraction(
            await _send('POST', '', body: body, timeLimit: _idTimeLimit),
          ) ??
          (throw const AiException(AiFailure.noAnswer));
    } on AiException catch (error) {
      if (error case AiException(failure: AiFailure.timedOut, status: null)) {
        throw const AiException(AiFailure.connectionLost);
      }
      rethrow;
    }
  }

  /// Asks until the answer is not in progress any more.
  Future<Interaction> _wait(Interaction interaction, String path) async {
    var overdue = AiFailure.timedOut;
    while (interaction.isInProgress) {
      final isOver = !_now().isBefore(_deadline);
      // A hidden app that is out of time only waits until it is shown.
      final timer = isOver && _isHidden ? null : Timer(_pause, _wake);
      await _next.future;
      timer?.cancel();
      _next = Completer();
      if (_isCancelled) throw const AiException(AiFailure.cancelled);
      if (!_now().isBefore(_deadline)) {
        if (_isHidden) continue;
        throw AiException(overdue);
      }
      try {
        final body = await _send('GET', path, cancel: _cancel);
        overdue = AiFailure.timedOut;
        interaction = parseInteraction(body) ?? interaction;
      } on AiException catch (error) {
        switch (error.status) {
          case null:
            overdue = AiFailure.connectionLost;
          case 429 || >= 500:
            overdue = AiFailure.timedOut;
          default:
            rethrow;
        }
      }
    }
    return interaction;
  }

  bool get _isHidden => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.hidden ||
    AppLifecycleState.paused ||
    AppLifecycleState.detached => true,
    _ => false,
  };

  void _onShow() {
    final least = _now().add(_timeToReturn);
    if (_deadline.isBefore(least)) _deadline = least;
    _wake();
  }

  void _wake() {
    if (!_next.isCompleted) _next.complete();
  }

  /// Tries once. If it fails, Google deletes the record by itself after some days.
  Future<void> _delete(String path, {required bool isInProgress}) async {
    for (final (method, path) in [
      // It is not documented what happens to work that is deleted before it is stopped.
      if (isInProgress) ('POST', '$path/cancel'),
      ('DELETE', path),
    ]) {
      try {
        await _send(method, path);
      } on AiException {
        // Nothing the user could do.
      }
    }
  }

  Future<String> _send(
    String method,
    String path, {
    Map<String, Object>? body,
    Duration timeLimit = _questionTimeLimit,
    Future<void>? cancel,
  }) => sendRequest(
    _http,
    method,
    Uri.parse('$_url$path'),
    key: _key,
    headers: {'x-goog-api-key': _key},
    body: body,
    timeLimit: timeLimit,
    cancel: cancel,
  );
}

Completion _completionOf(Interaction interaction) {
  final (id: _, :status, :content, :errors) = interaction;
  return switch (status) {
    'completed' when content.isNotEmpty => (content: content, isCut: false),
    'incomplete' => (content: content, isCut: true),
    // The documentation shows the code both as a name and as a part of an address.
    'failed' when errors.contains('resource_exhausted') =>
      throw const AiException(AiFailure.limit),
    'failed' when errors.contains('deadline_exceeded') =>
      throw const AiException(AiFailure.timedOut),
    _ => throw const AiException(AiFailure.noAnswer),
  };
}

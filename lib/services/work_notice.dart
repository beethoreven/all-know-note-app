import 'dart:async';

import 'package:flutter/services.dart';

import '../core/log.dart';

/// Tells the phone that long work is under way, so that it lets it go on when another app is in front
/// (WorkService.kt). Several may run at once: the notification shows the one that spoke last, and goes with
/// the last of them.
class WorkNotice {
  WorkNotice({Future<void> Function(String method, String? text)? call, this._clock = DateTime.now})
      : _call = call ?? _toPhone;

  static const _channel = MethodChannel('tw.com.tutorarthur.allknownote/work');

  static Future<void> _toPhone(String method, String? text) => _channel.invokeMethod<void>(method, text);

  final Future<void> Function(String method, String? text) _call;
  final DateTime Function() _clock;
  final _running = <String, String>{};
  DateTime? _told;

  /// Shows [text] for [who], from the first time on; null when it is over.
  void say(String who, String? text) {
    final was = _running.isNotEmpty;
    text == null ? _running.remove(who) : _running[who] = text;
    if (_running.isEmpty) {
      if (was) _send('stop', null);
      return;
    }
    final now = _clock();
    // Android drops updates that come faster than a few a second, the last one included.
    if (was && text != null && _told != null && now.difference(_told!).abs() < const Duration(seconds: 1)) return;
    _told = now;
    _send(was ? 'update' : 'show', text ?? _running.values.last);
  }

  // One after another: a "stop" must not overtake its "show".
  Future<void> _queue = Future.value();

  void _send(String method, String? text) => _queue = _queue.then((_) => _call(method, text)).catchError((Object e) {
        // The work goes on without it, as long as the app stays in front.
        AppLog.warn('work.notice_failed', {'method': method, 'type': e.runtimeType.toString()});
      });
}

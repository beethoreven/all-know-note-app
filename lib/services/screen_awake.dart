import '../core/log.dart';

/// Keeps the screen on while something runs that the phone would otherwise pause with it: a video, an
/// export, files on their way back to the phone. Several may want it at once; it goes back to normal with the
/// last of them.
class ScreenAwake {
  ScreenAwake(this._keepOn);

  final Future<void> Function(bool on) _keepOn;
  final _who = <String>{};

  Future<void> hold(String who, bool on) async {
    final was = _who.isNotEmpty;
    on ? _who.add(who) : _who.remove(who);
    if (_who.isNotEmpty == was) return;
    try {
      await _keepOn(!was);
    } catch (e) {
      // The work matters more than the screen.
      AppLog.warn('screen.keep_on_failed', {'type': e.runtimeType.toString()});
    }
  }
}

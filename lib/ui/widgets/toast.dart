import 'dart:async';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../theme.dart';

/// A short message near the bottom of the screen, above everything else the app shows.
void toast(BuildContext context, String message, {Duration duration = const Duration(seconds: 3)}) =>
    toaster(context)(message, duration: duration);

/// What shows messages, taken while [context] is still good: work that outlives its page tells how it ended
/// on whatever is showing by then.
void Function(String message, {Duration duration}) toaster(BuildContext context) {
  final host = context.findAncestorStateOfType<ToastHostState>();
  assert(host != null, 'no ToastHost: the message would show nowhere');
  return (message, {duration = const Duration(seconds: 3)}) => host?.show(message, duration);
}

/// The layer messages are drawn in: in MaterialApp's builder, around the whole Navigator.
///
/// ★ Not a SnackBar: that belongs to a page's Scaffold, and a dialog or a bottom sheet covers it, so a
///   failure told there looks like nothing happened. Nothing the Navigator opens can cover this.
class ToastHost extends StatefulWidget {
  const ToastHost({super.key, required this.child});

  final Widget child;

  @override
  State<ToastHost> createState() => ToastHostState();
}

class ToastHostState extends State<ToastHost> {
  String? _message;
  Timer? _timer;

  /// A new message replaces the one showing.
  void show(String message, Duration duration) {
    if (!mounted) return;
    _timer?.cancel();
    _timer = Timer(duration, _hide);
    setState(() => _message = message);
  }

  void _hide() {
    _timer?.cancel();
    if (mounted) setState(() => _message = null);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Clear of the tab bar, a page's buttons and the buttons at the end of a bottom sheet.
  static const _aboveButtons = 108.0;

  @override
  Widget build(BuildContext context) {
    final message = _message;
    final keyboard = MediaQuery.viewInsetsOf(context).bottom, edges = MediaQuery.viewPaddingOf(context);
    return Stack(children: [
      Positioned.fill(child: widget.child),
      if (message != null)
        Positioned(
          left: 16,
          right: 16,
          top: edges.top + 16,
          bottom: keyboard > 0 ? keyboard + 16 : edges.bottom + _aboveButtons,
          child: Align(alignment: Alignment.bottomCenter, child: _card(context, message)),
        ),
    ]);
  }

  Widget _card(BuildContext context, String message) {
    final c = context.colors;
    return Semantics(
      liveRegion: true,
      container: true,
      child: GestureDetector(
        onTap: _hide,
        child: Material(
          color: c.surface2,
          elevation: 8,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: BorderSide(color: c.accent)),
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Text(message, style: Theme.of(context).textTheme.bodyMedium!.copyWith(color: c.text)),
          ),
        ),
      ),
    );
  }
}

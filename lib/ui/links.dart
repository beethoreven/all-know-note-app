// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/log.dart';
import 'widgets/common.dart';

/// The kinds of address a note may open. Others could start something in another app.
const _schemes = {'http', 'https', 'mailto', 'tel'};

/// What the user typed or a note holds, as an address that can be opened; null when it isn't one.
Uri? addressOf(String text) {
  final t = text.trim();
  if (t.isEmpty || t.contains(RegExp(r'\s'))) return null;
  final uri = Uri.tryParse(t);
  if (uri == null) return null;
  if (_schemes.contains(uri.scheme)) return uri.scheme.startsWith('http') && uri.host.isEmpty ? null : uri;
  // "example.com/page": no scheme, or a host and port that look like one.
  if (uri.scheme.isNotEmpty && !RegExp(r'^[\w.-]+:\d+(/|$)').hasMatch(t)) return null;
  final web = Uri.tryParse('https://$t');
  return web != null && web.host.contains('.') ? web : null;
}

/// Opens a link of a note in the browser, the mail app or the phone app.
Future<void> openAddress(BuildContext context, String text) async {
  final uri = addressOf(text);
  var opened = false;
  if (uri != null) {
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      AppLog.warn('link.failed', {'type': e.runtimeType.toString()});
    }
  }
  if (!opened && context.mounted) toast(context, '無法打開這個連結');
}

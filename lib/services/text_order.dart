import 'package:flutter/services.dart';

/// Order by name as Taiwanese phones do (Chinese by strokes). Android knows it
/// (android/app/src/main/kotlin/.../TextOrderChannel.kt); Dart and SQLite only compare character codes.
abstract final class TextOrder {
  static const _channel = MethodChannel('tw.com.tutorarthur.allknownote/text_order');

  static Future<List<T>> sorted<T>(List<T> items, String Function(T) text) async {
    if (items.length < 2) return items;
    try {
      final order = await _channel.invokeListMethod<int>('order', [for (final i in items) text(i)]);
      if (order != null && order.length == items.length) return [for (final i in order) items[i]];
    } on MissingPluginException {
      // Tests.
    } on PlatformException {
      // Better some order than none.
    }
    return [...items]..sort((a, b) => text(a).compareTo(text(b)));
  }
}

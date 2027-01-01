// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_quill/flutter_quill.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'state/providers.dart';
import 'ui/gate.dart';
import 'ui/theme.dart';
import 'ui/widgets/toast.dart';

class AllKnowNoteApp extends ConsumerWidget {
  const AllKnowNoteApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = settingsOf(ref);
    return MaterialApp(
      title: '全知筆記',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: settings.themeMode,
      locale: const Locale('zh', 'TW'),
      supportedLocales: const [Locale('zh', 'TW')],
      localizationsDelegates: const [
        // ignore: deprecated_member_use
        ...GlobalMaterialLocalizations.delegates,
        FlutterQuillLocalizations.delegate,
      ],
      // Around the Navigator: messages show above every page, dialog and sheet.
      builder: (_, child) => ToastHost(child: child!),
      home: const AppGate(),
    );
  }
}

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Wraps [child] in the app theme, translations and the given locale (Arabic → RTL).
Widget wrap(Widget child, {Locale locale = const Locale('ar')}) => MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: glTheme(Brightness.dark),
      locale: locale,
      supportedLocales: GlLocalizations.supportedLocales,
      localizationsDelegates: GlLocalizations.localizationsDelegates,
      home: Scaffold(body: Center(child: child)),
    );

/// Loads the bundled font so goldens show real glyphs instead of the test font's boxes.
Future<void> loadBundledFont() async {
  final loader = FontLoader(glFontFamily);
  for (final f in ['IBMPlexSansArabic-Regular.ttf', 'IBMPlexSansArabic-Bold.ttf']) {
    final bytes = File('fonts/$f').readAsBytesSync();
    loader.addFont(Future.value(ByteData.sublistView(bytes)));
  }
  await loader.load();

  // Icons are a font too; load it from the Flutter SDK so goldens show glyphs, not boxes.
  final sdk = Platform.environment['FLUTTER_ROOT'] ?? File(Platform.resolvedExecutable).parent.parent.parent.parent.parent.path;
  final icons = File('$sdk/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) {
    await (FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(icons.readAsBytesSync())))).load();
  }
}

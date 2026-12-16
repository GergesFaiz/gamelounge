import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'offline/local_store.dart';

/// Web build for the Playwright run: the accessibility tree is always on, so the browser test can find
/// widgets by role and label, and `?lang=en` switches the language for screenshots.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SemanticsBinding.instance.ensureSemantics();
  runApp(ProviderScope(
    overrides: [
      appLocaleProvider.overrideWithValue(localeFromUri(Uri.base)),
      localStoreProvider.overrideWithValue(openLocalStore()),
    ],
    child: const GameLoungeApp(),
  ));
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/providers.dart';
import 'offline/local_store.dart';

void main() => runApp(ProviderScope(
      overrides: [localStoreProvider.overrideWithValue(openLocalStore())],
      child: const GameLoungeApp(),
    ));

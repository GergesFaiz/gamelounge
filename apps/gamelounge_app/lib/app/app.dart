import 'package:material_ui/material_ui.dart';

import 'router.dart';

class GameLoungeApp extends StatefulWidget {
  const GameLoungeApp({super.key});

  @override
  State<GameLoungeApp> createState() => _GameLoungeAppState();
}

class _GameLoungeAppState extends State<GameLoungeApp> {
  final _router = buildRouter();

  @override
  void dispose() {
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp.router(
        debugShowCheckedModeBanner: false,
        routerConfig: _router,
      );
}

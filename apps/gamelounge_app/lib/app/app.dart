import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../features/orders/order_alerts_host.dart';
import '../offline/till_status_bar.dart';
import 'providers.dart';

class GameLoungeApp extends ConsumerWidget {
  const GameLoungeApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => MaterialApp.router(
        debugShowCheckedModeBanner: false,
        onGenerateTitle: (context) => GlLocalizations.of(context).appTitle,
        theme: glTheme(Brightness.dark),
        locale: ref.watch(appLocaleProvider),
        localizationsDelegates: GlLocalizations.localizationsDelegates,
        supportedLocales: GlLocalizations.supportedLocales,
        routerConfig: ref.watch(routerProvider),
        builder: (context, child) => OrderAlertsHost(child: TillHost(child: child ?? const SizedBox.shrink())),
      );
}

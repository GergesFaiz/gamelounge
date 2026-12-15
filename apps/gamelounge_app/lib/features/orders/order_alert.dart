import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, Locale, WidgetsBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';

import '../../app/providers.dart';

/// What the till does when a new order needs a decision.
abstract class OrderAlert {
  Future<void> newOrder(OrderDto order);
}

final orderAlertProvider = Provider<OrderAlert>((ref) => SystemOrderAlert(locale: ref.watch(appLocaleProvider)));

/// Ids that already alerted during this app run, so a reload never rings twice for one order.
final alertedOrdersProvider = Provider<Set<String>>((ref) => {});

/// Plays the chime on every platform and, on Windows only (phone push is a later phase), shows a
/// notification while the window is not focused. Failures are swallowed: an alert must never break the till.
class SystemOrderAlert implements OrderAlert {
  SystemOrderAlert({required this.locale});
  final Locale locale;

  static const _appName = 'GameLounge';
  static const _notificationId = 1;

  AudioPlayer? _player;
  FlutterLocalNotificationsPlugin? _notifications;

  @override
  Future<void> newOrder(OrderDto order) async {
    await _playSound();
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.windows && !_windowFocused()) await _notify(order);
  }

  // Before the first frame the lifecycle is unknown; treat that as focused (no toast at start-up).
  bool _windowFocused() {
    final s = WidgetsBinding.instance.lifecycleState;
    return s == null || s == AppLifecycleState.resumed;
  }

  Future<void> _playSound() async {
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.play(AssetSource('sounds/new_order.wav'));
    } on Object {
      // No audio device or an unsupported platform.
    }
  }

  Future<void> _notify(OrderDto order) async {
    try {
      final plugin = _notifications ??= await _initNotifications();
      final t = lookupGlLocalizations(locale);
      await plugin.show(
        id: _notificationId,
        title: t.orderNewNotificationTitle,
        body: t.orderNewNotificationBody(order.deviceName),
      );
    } on Object {
      // Notifications are an extra; the sound already played.
    }
  }

  Future<FlutterLocalNotificationsPlugin> _initNotifications() async {
    final plugin = FlutterLocalNotificationsPlugin();
    await plugin.initialize(
      settings: const InitializationSettings(
        windows: WindowsInitializationSettings(
          appName: _appName,
          appUserModelId: 'GameLounge.Till.Orders',
          guid: '6c08f375-94e8-436b-bb37-46d957bfa162',
        ),
      ),
    );
    return plugin;
  }
}

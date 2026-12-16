import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart' show Locale;

import '../features/auth/secure_token_store.dart';
import '../offline/local_store.dart';
import '../offline/till_api.dart';

export '../features/auth/auth_controller.dart' show AuthState, authControllerProvider;
export 'router.dart' show routerProvider;

/// API origin, set per build: `--dart-define=GL_API_URL=https://api.example.com`.
const apiBaseUrl = String.fromEnvironment('GL_API_URL', defaultValue: 'http://localhost:8080');

final tokenStoreProvider = Provider<TokenStore>((ref) => SecureTokenStore());

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(BaseOptions(
    baseUrl: apiBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
    contentType: Headers.jsonContentType,
  ));
  ref.onDispose(dio.close);
  return dio;
});

/// Where the offline till keeps its state; null (the default, and in tests) means no offline till.
final localStoreProvider = Provider<LocalStore?>((ref) => null);

final apiProvider = Provider<GlApi>((ref) {
  final dio = ref.watch(dioProvider);
  final tokens = ref.watch(tokenStoreProvider);
  final store = ref.watch(localStoreProvider);
  if (store == null) return GlApi(dio: dio, tokens: tokens);
  return TillApi(
    dio: dio,
    tokens: tokens,
    store: store,
    deviceNow: ref.watch(deviceClockProvider),
    monotonic: ref.watch(monotonicClockProvider),
    alwaysTill: !kIsWeb && defaultTargetPlatform == TargetPlatform.windows,
  );
});

/// Moves when an offline till sync may have changed what the screens show.
final tillSyncProvider = NotifierProvider<TillSync, int>(TillSync.new);

class TillSync extends Notifier<int> {
  @override
  int build() => 0;

  void bump() => state++;
}

/// Device wall clock, for calendar dates only (the shop's "today"); overridden in tests. Timers use a ServerClock.
final deviceClockProvider = Provider<DateTime Function()>((ref) => () => DateTime.now().toUtc());

/// Monotonic clock behind every ServerClock; overridden in tests.
final monotonicClockProvider = Provider<MonotonicClock>((ref) => monotonicNow);

/// Opens a fresh realtime connection; the floor controller owns and closes it.
final floorRealtimeFactoryProvider = Provider<FloorRealtime Function()>((ref) {
  final tokens = ref.watch(tokenStoreProvider);
  return () => SignalRFloorRealtime(baseUrl: apiBaseUrl, accessToken: () async => (await tokens.read())?.accessToken);
});

/// The UI language. Arabic by default; the e2e entry point can switch it from the URL.
final appLocaleProvider = Provider<Locale>((ref) => const Locale('ar'));

/// `?lang=en` selects English; anything else is Arabic.
Locale localeFromUri(Uri uri) => Locale(uri.queryParameters['lang'] == 'en' ? 'en' : 'ar');

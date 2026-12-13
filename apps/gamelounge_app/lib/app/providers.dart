import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart' show Locale;

import '../features/auth/secure_token_store.dart';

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

final apiProvider = Provider<GlApi>((ref) => GlApi(dio: ref.watch(dioProvider), tokens: ref.watch(tokenStoreProvider)));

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

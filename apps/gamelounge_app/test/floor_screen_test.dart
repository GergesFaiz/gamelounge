import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';

const floorPath = '/api/v1/branches/${FakeBackend.branchId}/floor';
final serverNow = DateTime.utc(2026, 12, 13, 20);
final guidRe = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

late FakeBackend backend;
late FakeRealtime rt;
late DateTime deviceNow;

/// Boots straight onto the cashier floor (stored tokens) with [devices].
Future<void> pumpFloor(WidgetTester tester, List<Json> devices) async {
  backend = FakeBackend()
    ..signInAs(Role.cashier)
    ..on('GET', floorPath, (_) => FakeResponse(200, {'serverNowUtc': serverNow.toIso8601String(), 'devices': devices}));
  rt = FakeRealtime();
  deviceNow = serverNow;
  final tokens = MemoryTokenStore();
  await tokens.write(const AuthTokens(accessToken: 'a', refreshToken: 'r'));
  await pumpApp(tester, backend, tokens: tokens, overrides: [
    floorRealtimeFactoryProvider.overrideWithValue(() => rt),
    deviceClockProvider.overrideWithValue(() => deviceNow),
  ]);
}

Finder card(String id) => find.byKey(Key('device-$id'));

void main() {
  testWidgets('tapping_available_device_opens_start_sheet', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('start-session-sheet')), findsOneWidget);
  });

  testWidgets('start_posts_session_with_generated_guid_and_same_guid_on_retry', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);
    var calls = 0;
    backend.on('POST', '/api/v1/devices/d1/sessions', (r) {
      calls++;
      if (calls == 1) throw DioException.connectionError(requestOptions: r, reason: 'offline');
      return FakeResponse(201, {
        'id': (r.data as Json)['sessionId'], 'deviceId': 'd1', 'branchId': FakeBackend.branchId, 'status': 'Running', 'mode': 'Single',
        'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
      });
    });

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start-session-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start-session-error')), findsOneWidget);

    await tester.tap(find.byKey(const Key('start-session-submit')));
    await tester.pumpAndSettle();

    final ids = backend.requests.where((r) => r.path == '/api/v1/devices/d1/sessions').map((r) => (r.data as Json)['sessionId']).toList();
    expect(ids, hasLength(2));
    expect(ids.first, matches(guidRe));
    expect(ids.last, ids.first);
    expect(find.byKey(const Key('start-session-sheet')), findsNothing);
  });

  testWidgets('double_tap_on_start_sends_one_request', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);
    final gate = Completer<void>();
    backend.on('POST', '/api/v1/devices/d1/sessions', (r) async {
      await gate.future;
      return FakeResponse(201, {
        'id': (r.data as Json)['sessionId'], 'deviceId': 'd1', 'branchId': FakeBackend.branchId, 'status': 'Running', 'mode': 'Single',
        'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
      });
    });

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start-session-submit')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('start-session-submit')), warnIfMissed: false);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();

    expect(backend.count('POST', '/api/v1/devices/d1/sessions'), 1);
  });

  testWidgets('running_card_shows_ticking_timer', (tester) async {
    await pumpFloor(tester, [deviceJson('d1', status: 'Running', startedAt: serverNow)]);
    expect(find.descendant(of: card('d1'), matching: find.text(formatElapsed(Duration.zero, 'ar'))), findsOneWidget);

    deviceNow = deviceNow.add(const Duration(seconds: 61));
    await tester.pump(const Duration(seconds: 1));

    expect(find.descendant(of: card('d1'), matching: find.text('٠٠:٠١:٠١')), findsOneWidget);
  });

  testWidgets('move_sheet_lists_only_available_devices', (tester) async {
    await pumpFloor(tester, [
      deviceJson('d1', status: 'Running', startedAt: serverNow),
      deviceJson('d2'),
      deviceJson('d3', status: 'Running', startedAt: serverNow),
      deviceJson('d4', status: 'Disabled'),
      deviceJson('d5'),
    ]);

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-move')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('move-target-d2')), findsOneWidget);
    expect(find.byKey(const Key('move-target-d5')), findsOneWidget);
    expect(find.byKey(const Key('move-target-d1')), findsNothing);
    expect(find.byKey(const Key('move-target-d3')), findsNothing);
    expect(find.byKey(const Key('move-target-d4')), findsNothing);
  });

  testWidgets('move_posts_target_device', (tester) async {
    await pumpFloor(tester, [deviceJson('d1', status: 'Running', startedAt: serverNow), deviceJson('d2')]);
    backend.on('POST', '/api/v1/sessions/s-d1/move', (_) => FakeResponse(200, {
          'id': 's-d1', 'deviceId': 'd2', 'branchId': FakeBackend.branchId, 'status': 'Running', 'mode': 'Single',
          'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
        }));

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-move')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('move-target-d2')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', '/api/v1/sessions/s-d1/move'), {'deviceId': 'd2'});
  });

  testWidgets('pause_on_running_session_posts_pause', (tester) async {
    await pumpFloor(tester, [deviceJson('d1', status: 'Running', startedAt: serverNow)]);
    backend.on('POST', '/api/v1/sessions/s-d1/pause', (_) => FakeResponse(200, {
          'id': 's-d1', 'deviceId': 'd1', 'branchId': FakeBackend.branchId, 'status': 'Paused', 'mode': 'Single',
          'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
        }));

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-pause')));
    await tester.pumpAndSettle();

    expect(backend.count('POST', '/api/v1/sessions/s-d1/pause'), 1);
  });

  testWidgets('reconnecting_banner_visible_when_connection_down', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);
    rt.set(ConnectionStatus.connected);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reconnecting-banner')), findsNothing);

    rt.set(ConnectionStatus.reconnecting);
    await tester.pump();

    expect(find.byKey(const Key('reconnecting-banner')), findsOneWidget);
  });
}

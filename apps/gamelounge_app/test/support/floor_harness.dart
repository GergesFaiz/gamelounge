import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gl_api/gl_api.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_backend.dart';
import 'fake_realtime.dart';

const floorPath = '/api/v1/branches/${FakeBackend.branchId}/floor';
final serverNow = DateTime.utc(2026, 12, 13, 20);

late FakeBackend backend;
late FakeRealtime rt;
late DateTime deviceNow;
late Duration mono;
late TokenStore tokens;

/// Boots straight past login (stored tokens) as [role], with [devices] on the floor.
/// [routes] registers extra answers before the first frame. The current shift defaults to an open one.
Future<void> pumpFloor(WidgetTester tester, List<Json> devices, {Role role = Role.cashier, void Function(FakeBackend b)? routes, List<Override> overrides = const []}) async {
  backend = FakeBackend()
    ..signInAs(role)
    ..on('GET', floorPath, (_) => FakeResponse(200, {'serverNowUtc': serverNow.toIso8601String(), 'devices': devices}))
    ..on('GET', '/api/v1/branches/${FakeBackend.branchId}/shifts/current', (_) => FakeResponse(200, {
          'id': 'sh0', 'branchId': FakeBackend.branchId, 'openedByUserId': 'u1', 'openedAtUtc': serverNow.toIso8601String(),
          'openingCash': 0, 'expectedCash': 0, 'closedAtUtc': null,
        }));
  routes?.call(backend);
  rt = FakeRealtime();
  deviceNow = serverNow;
  mono = Duration.zero;
  tokens = MemoryTokenStore();
  await tokens.write(const AuthTokens(accessToken: 'a', refreshToken: 'r'));
  await pumpApp(tester, backend, tokens: tokens, overrides: [
    floorRealtimeFactoryProvider.overrideWithValue(() => rt),
    deviceClockProvider.overrideWithValue(() => deviceNow),
    monotonicClockProvider.overrideWithValue(() => mono),
    ...overrides,
  ]);
}

Finder card(String id) => find.byKey(Key('device-$id'));

Json sessionJson(String id, String deviceId, {String status = 'Running'}) => {
      'id': id, 'deviceId': deviceId, 'branchId': FakeBackend.branchId, 'status': status, 'mode': 'Single',
      'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
    };

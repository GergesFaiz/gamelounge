import 'dart:async';

import 'package:dio/dio.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gamelounge_app/features/floor/floor_controller.dart';
import 'package:gl_api/gl_api.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';

final serverNow = DateTime.utc(2026, 12, 13, 20);
const floorPath = '/api/v1/branches/b1/floor';

void main() {
  late FakeBackend backend;
  late FakeRealtime rt;
  late ProviderContainer container;
  late DateTime deviceNow;
  late Duration mono;

  void boot(FakeAsync async, {List<Json>? devices}) {
    backend = FakeBackend()
      ..on('GET', floorPath, (_) => FakeResponse(200, {'serverNowUtc': serverNow.toIso8601String(), 'devices': devices ?? [deviceJson('d1'), deviceJson('d2')]}));
    rt = FakeRealtime();
    final dio = Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = backend;
    container = ProviderContainer(overrides: [
      tokenStoreProvider.overrideWithValue(MemoryTokenStore()),
      dioProvider.overrideWithValue(dio),
      floorRealtimeFactoryProvider.overrideWithValue(() => rt),
      deviceClockProvider.overrideWithValue(() => deviceNow),
      monotonicClockProvider.overrideWithValue(() => mono),
    ]);
    container.listen(floorControllerProvider('b1'), (_, _) {});
    async.elapse(const Duration(milliseconds: 10));
  }

  FloorState state() => container.read(floorControllerProvider('b1')).requireValue;

  setUp(() {
    deviceNow = serverNow;
    mono = Duration.zero;
  });

  test('snapshot_then_push_updates_one_device', () {
    fakeAsync((async) {
      boot(async);
      expect(state().devices.map((d) => d.status), [DeviceStatus.available, DeviceStatus.available]);
      expect(rt.joined, ['b1']);

      rt.changes.add(DeviceStateDto.fromJson(deviceJson('d2', status: 'Running', startedAt: serverNow)));
      async.elapse(const Duration(milliseconds: 10));

      expect(state().devices.map((d) => d.status), [DeviceStatus.available, DeviceStatus.running]);
      container.dispose();
    });
  });

  test('device_clock_10_minutes_fast_still_yields_server_elapsed', () {
    fakeAsync((async) {
      deviceNow = serverNow.add(const Duration(minutes: 10));
      boot(async, devices: [deviceJson('d1', status: 'Running', startedAt: serverNow.subtract(const Duration(hours: 1)))]);

      final s = state();
      expect(s.clock.nowUtc(), serverNow);
      expect(s.devices.single.session!.elapsed(s.clock.nowUtc()), const Duration(hours: 1));

      mono += const Duration(seconds: 5);
      expect(s.devices.single.session!.elapsed(s.clock.nowUtc()), const Duration(hours: 1, seconds: 5));
      container.dispose();
    });
  });

  test('wall_clock_correction_while_connected_does_not_move_timers', () {
    fakeAsync((async) {
      boot(async, devices: [deviceJson('d1', status: 'Running', startedAt: serverNow)]);
      final s = state();

      deviceNow = deviceNow.add(const Duration(minutes: 10)); // NTP or the cashier fixes the clock

      expect(s.clock.nowUtc(), serverNow);
      container.dispose();
    });
  });

  test('reconnect_reloads_snapshot', () {
    fakeAsync((async) {
      boot(async);
      rt.set(ConnectionStatus.connected);
      async.elapse(const Duration(milliseconds: 10));
      final before = backend.count('GET', floorPath);

      rt.set(ConnectionStatus.reconnecting);
      rt.set(ConnectionStatus.connected);
      async.elapse(const Duration(milliseconds: 10));

      expect(backend.count('GET', floorPath), before + 1);
      container.dispose();
    });
  });

  test('reconnect_during_a_hung_poll_still_reloads_afterwards', () {
    fakeAsync((async) {
      boot(async);
      rt.set(ConnectionStatus.connected);
      async.elapse(const Duration(milliseconds: 10));
      final gate = Completer<void>();
      backend.on('GET', floorPath, (r) async {
        await gate.future;
        throw DioException.connectionError(requestOptions: r, reason: 'offline');
      });

      rt.set(ConnectionStatus.reconnecting);
      async.elapse(const Duration(seconds: 5)); // a poll starts and hangs
      backend.on('GET', floorPath, (_) => FakeResponse(200, {
            'serverNowUtc': serverNow.toIso8601String(),
            'devices': [deviceJson('d1', status: 'Running', startedAt: serverNow), deviceJson('d2')],
          }));
      rt.set(ConnectionStatus.connected); // its reload must not be lost
      async.elapse(const Duration(milliseconds: 10));
      gate.complete();
      async.elapse(const Duration(milliseconds: 10));

      expect(state().devices.first.status, DeviceStatus.running);
      container.dispose();
    });
  });

  test('push_arriving_during_a_reload_survives_the_older_snapshot', () {
    fakeAsync((async) {
      boot(async);
      final gate = Completer<void>();
      backend.on('GET', floorPath, (_) async {
        await gate.future; // the snapshot was read before the push below
        return FakeResponse(200, {'serverNowUtc': serverNow.toIso8601String(), 'devices': [deviceJson('d1'), deviceJson('d2')]});
      });

      rt.set(ConnectionStatus.connected);
      async.elapse(const Duration(milliseconds: 10));
      rt.changes.add(DeviceStateDto.fromJson(deviceJson('d2', status: 'Running', startedAt: serverNow)));
      async.elapse(const Duration(milliseconds: 10));
      gate.complete();
      async.elapse(const Duration(milliseconds: 10));

      expect(state().devices.map((d) => d.status), [DeviceStatus.available, DeviceStatus.running]);
      container.dispose();
    });
  });

  test('hub_down_falls_back_to_polling_every_5s', () {
    fakeAsync((async) {
      boot(async);
      rt.set(ConnectionStatus.connected);
      async.elapse(const Duration(milliseconds: 10));
      final before = backend.count('GET', floorPath);

      async.elapse(const Duration(seconds: 12));
      expect(backend.count('GET', floorPath), before, reason: 'no polling while the hub is up');

      rt.set(ConnectionStatus.reconnecting);
      async.elapse(const Duration(seconds: 15));
      expect(backend.count('GET', floorPath), before + 3);

      rt.set(ConnectionStatus.connected);
      async.elapse(const Duration(milliseconds: 10));
      final afterReconnect = backend.count('GET', floorPath);
      async.elapse(const Duration(seconds: 20));
      expect(backend.count('GET', floorPath), afterReconnect, reason: 'polling stops once reconnected');
      container.dispose();
    });
  });

  test('connection_status_is_reconnecting_while_down', () {
    fakeAsync((async) {
      boot(async);
      rt.set(ConnectionStatus.connected);
      async.elapse(const Duration(milliseconds: 10));
      expect(state().connection, ConnectionStatus.connected);

      rt.set(ConnectionStatus.reconnecting);
      async.elapse(const Duration(milliseconds: 10));

      expect(state().connection, ConnectionStatus.reconnecting);
      container.dispose();
    });
  });

  test('failed_poll_keeps_last_known_floor', () {
    fakeAsync((async) {
      boot(async);
      backend.on('GET', floorPath, (r) => throw DioException.connectionError(requestOptions: r, reason: 'offline'));

      rt.set(ConnectionStatus.reconnecting);
      async.elapse(const Duration(seconds: 6));

      expect(state().devices, hasLength(2));
      expect(state().connection, ConnectionStatus.reconnecting);
      container.dispose();
    });
  });

  test('disposing_closes_the_realtime_connection', () {
    fakeAsync((async) {
      boot(async);
      container.dispose();
      async.elapse(const Duration(milliseconds: 10));

      expect(rt.closed, isTrue);
    });
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/offline/till_api.dart';
import 'package:gamelounge_app/offline/till_projection.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';

import 'support/fake_backend.dart';
import 'support/fake_till.dart';

const branch = FakeBackend.branchId;

Future<void> start(TillApi api, {String id = 's1', String device = 'd1'}) async {
  await api.startSession(deviceId: device, sessionId: id, mode: DeviceMode.single, controllers: 2);
}

Future<DeviceStateDto> device(TillApi api, String id) async => (await api.floor(branch)).devices.singleWhere((d) => d.deviceId == id);

PaymentLine cash(int pounds) => PaymentLine(PaymentMethod.cash, Money(pounds * 100));

Matcher refusal(int status, [String? code]) =>
    throwsA(isA<ApiError>().having((e) => e.status, 'status', status).having((e) => e.code, 'code', code ?? anything));

void main() {
  late FakeTill server;
  setUp(() => server = FakeTill());

  test('online_actions_are_sent_at_once', () async {
    final api = await server.ready();

    await start(api);

    final sent = server.received.single;
    expect(
      (sent['type'], sent['sessionId'], sent['deviceId'], sent['byUserId'], sent['live'], sent['ratePerHour']),
      ('start', 's1', 'd1', 'u1', true, 40),
    );
    expect(sent['atUtc'], noon.toIso8601String());
    expect(api.status.value.pending, 0);
  });

  test('a_live_refusal_surfaces_as_ApiError_and_is_not_queued', () async {
    final api = await server.ready();
    server.refuse['start'] = 'deviceBusy';

    await expectLater(start(api), refusal(409, 'deviceBusy'));

    expect(api.status.value.pending, 0);
    expect(api.status.value.failed, 0);
  });

  test('offline_actions_succeed_locally_and_show_on_the_floor', () async {
    final api = await server.ready();
    server.down = true;

    await start(api);
    await api.addItem('s1', productId: 'tea', quantity: 2);
    await api.pause('s1');

    final d = await device(api, 'd1');
    expect(d.status, DeviceStatus.paused);
    expect(d.session!.sessionId, 's1');
    expect((await api.sessionItems('s1')).single.quantity, 2);
    expect((await api.products()).single.name, 'Tea');
    expect((api.status.value.offline, api.status.value.pending), (true, 3));
  });

  test('queued_actions_are_sent_in_order_when_the_server_returns', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);
    await api.changeMode('s1', DeviceMode.multi);
    await api.move('s1', 'd2');
    final queued = [for (final q in (await server.stored())['queue'] as List<dynamic>) (q as Json)['command'] as Json];

    server.down = false;
    await api.tick();

    expect(server.received.map((c) => c['type']), ['start', 'mode', 'move']);
    expect(server.received.map((c) => c['id']), queued.map((c) => c['id']));
    expect(server.received.any((c) => c['live'] == true), isFalse);
    expect((api.status.value.offline, api.status.value.pending), (false, 0));
  });

  test('a_restart_offline_keeps_floor_shift_queue_and_timers', () async {
    var api = await server.ready();
    server.down = true;
    await start(api);
    server.advance(const Duration(minutes: 30));
    await api.tick();

    server.deviceNow = noon.subtract(const Duration(days: 1)); // the battery died and the clock reset
    server.monotonic = Duration.zero;
    api = await server.open();
    expect((await api.me()).name, 'Mona');
    expect((await api.branches()).single.id, branch);
    final floor = await api.floor(branch);
    await api.pause('s1');

    expect(floor.serverNowUtc.isBefore(noon.add(const Duration(minutes: 30))), isFalse);
    expect((await api.currentShift(branch))!.expectedCash, const Money(10000));
    expect(api.status.value.pending, 2);
    final pause = ((await server.stored())['queue'] as List<dynamic>).last as Json;
    expect((pause['command'] as Json)['clockSuspect'], isTrue);
  });

  test('a_lost_answer_resends_the_same_id', () async {
    final api = await server.ready();
    server.loseAnswer = true;

    await start(api);
    expect(api.status.value.pending, 1);
    server.down = false;
    await api.tick();

    expect(server.received, hasLength(2));
    expect(server.received[1]['id'], server.received[0]['id']);
    expect(api.status.value.pending, 0);
  });

  test('an_offline_checkout_bills_like_the_server_and_fills_the_drawer', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);
    server.advance(const Duration(minutes: 90));
    await api.addItem('s1', productId: 'tea', quantity: 2);

    expect((await api.bill('s1')).total, const Money(7000));
    final receipt = await api.checkout('s1', discount: Money.zero, payments: [cash(100)]);

    expect((receipt.total, receipt.change), (const Money(7000), const Money(3000)));
    expect((await device(api, 'd1')).status, DeviceStatus.available);
    expect((await api.currentShift(branch))!.expectedCash, const Money(17000));
    final queued = ((await server.stored())['queue'] as List<dynamic>).last as Json;
    expect((queued['command'] as Json)['total'], 70);
  });

  test('offline_the_till_refuses_what_the_server_would', () async {
    server.snapshot = tillSnapshot(orders: [pendingOrder('o1', 's1')]);
    final api = await server.ready();
    server.down = true;
    await start(api);
    server.advance(const Duration(hours: 1));

    await expectLater(start(api, id: 's2'), refusal(409, 'deviceBusy'));
    await expectLater(api.checkout('s1', discount: Money.zero, payments: [cash(100)]), refusal(409, 'pendingOrders'));
    await api.rejectOrder('o1', reason: RejectReason.outOfStock);
    await expectLater(api.checkout('s1', discount: Money.zero, payments: [cash(10)]), refusal(422));
    await expectLater(api.checkout('s1', discount: const Money(100), payments: [cash(100)]), refusal(403));
    await expectLater(api.openShift(branch, Money.zero), refusal(409));

    expect(api.status.value.pending, 2);
  });

  test('a_shift_sale_expense_and_close_work_offline', () async {
    server.snapshot = tillSnapshot(shift: false);
    final api = await server.ready();
    server.down = true;

    await expectLater(
      api.createSale(branch, saleId: 'x1', lines: [(productId: 'tea', quantity: 1)], discount: Money.zero, payments: [cash(5)]),
      refusal(409),
    );
    final shift = await api.openShift(branch, const Money(10000));
    final sale = await api.createSale(
      branch,
      saleId: 'x1',
      lines: [(productId: 'tea', quantity: 4)],
      discount: Money.zero,
      payments: [cash(50)],
    );
    await api.addExpense(shift.id, amount: const Money(3000), note: 'ice');
    final summary = await api.closeShift(shift.id, const Money(9000));

    expect((sale.total, sale.change), (const Money(2000), const Money(3000)));
    expect((summary.expectedCash, summary.countedCash, summary.difference), (const Money(9000), const Money(9000), Money.zero));
    expect(summary.paymentsByMethod[PaymentMethod.cash], const Money(2000));
    expect(await api.currentShift(branch), isNull);
    expect(api.status.value.pending, 4);
  });

  test('accepting_an_order_offline_puts_it_on_the_bill', () async {
    server.snapshot =
        tillSnapshot(devices: [busyDevice('d1', 's1', pendingOrders: 1), idleDevice('d2')], orders: [pendingOrder('o1', 's1')])
          ..['sessions'] = [
            {'sessionId': 's1', 'items': <dynamic>[]},
          ];
    final api = await server.ready();
    server.down = true;
    expect((await device(api, 'd1')).pendingOrders, 1);

    final order = await api.acceptOrder('o1');

    expect(order.status, OrderStatus.accepted);
    expect(await api.orders(branch), isEmpty);
    expect((await device(api, 'd1')).pendingOrders, 0);
    expect((await api.sessionItems('s1')).single.fromOrder, isTrue);
  });

  test('logout_is_refused_while_actions_wait', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);

    await expectLater(api.logout(), throwsA(isA<TillBusy>()));
    expect(await server.tokens.read(), isNotNull);

    server.down = false;
    await api.logout();

    expect(server.received.single['type'], 'start');
    expect(await server.tokens.read(), isNull);
  });

  test('a_refusal_on_replay_is_listed_as_failed_and_blocks_nothing', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);
    await api.addItem('s1', productId: 'tea', quantity: 1);

    server.down = false;
    server.refuse['start'] = 'deviceBusy';
    await api.tick();

    expect((api.status.value.pending, api.status.value.failed), (0, 1));
    expect(server.received, hasLength(2));
  });

  test('a_second_user_does_not_take_over_queued_actions', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);

    server.down = false;
    server.backend.on(
      'GET',
      '/api/v1/me',
      (_) => FakeResponse(200, {'userId': 'u2', 'shopId': FakeBackend.shopId, 'name': 'Ali', 'role': 'Cashier'}),
    );
    await api.me();
    await start(api, id: 's2', device: 'd2');

    expect(server.received.map((c) => c['byUserId']), ['u1', 'u2']);
  });

  test('a_cashier_till_sends_the_heartbeat', () async {
    final api = await server.ready();

    await api.tick();

    expect(server.heartbeats.last, isTrue);
  });

  test('a_command_the_server_will_never_accept_is_set_aside_and_the_rest_go_through', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);
    await api.addItem('s1', productId: 'tea', quantity: 1);
    await api.pause('s1');

    server
      ..down = false
      ..failWith = 400
      ..poison.add('item');
    await api.tick();

    expect((api.status.value.pending, api.status.value.failed), (0, 1));
    expect((await api.failedActions()).single.type, 'item');
    expect(server.received.where((c) => c['type'] == 'pause'), isNotEmpty);
  });

  test('a_server_error_keeps_the_queue_and_does_not_freeze_the_till', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);

    server
      ..down = false
      ..failWith = 500;
    await api.tick();

    expect((api.status.value.pending, api.status.value.serverError, api.status.value.failed), (1, true, 0));
    expect((await device(api, 'd1')).status, DeviceStatus.running);
    await api.pause('s1');
    expect(api.status.value.pending, 2);

    server.failWith = null;
    await api.tick();
    expect((api.status.value.pending, api.status.value.serverError), (0, false));
  });

  test('a_refused_batch_does_not_break_the_screens', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);

    server
      ..down = false
      ..failWith = 403;

    expect((await device(api, 'd1')).status, DeviceStatus.running);
    await api.tick();
    expect((api.status.value.pending, api.status.value.failed), (1, 0));
  });

  test('an_expired_sign_in_keeps_the_queue_and_sends_it_after_signing_in_again', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);

    server
      ..down = false
      ..failWith = 401;
    server.backend.on('POST', '/api/v1/auth/refresh', (_) => FakeResponse(401, {'title': 'no', 'status': 401}));
    await expectLater(api.tick(), throwsA(isA<SessionExpired>()));
    expect(api.status.value.pending, 1);

    server.failWith = null;
    await server.tokens.write(const AuthTokens(accessToken: 'a2', refreshToken: 'r2'));
    await api.me();
    await api.tick();

    expect(server.received.last['type'], 'start');
    expect(api.status.value.pending, 0);
  });

  test('a_save_that_fails_after_the_server_applied_is_not_reported_as_a_failed_action', () async {
    final api = await server.ready();
    server.backend.on('POST', '/api/v1/branches/$branch/till/commands', (r) {
      server.store.broken = true;
      final command = ((r.data as Json)['commands'] as List<dynamic>).single as Json;
      server.snapshot = applyCommand(server.snapshot, command);
      return FakeResponse(200, {
        'results': [
          {'id': command['id'], 'outcome': 'applied', 'code': null, 'detail': null},
        ],
        'snapshot': server.snapshot,
      });
    });

    await start(api);

    expect((await device(api, 'd1')).status, DeviceStatus.running);
  });

  test('offline_an_action_that_cannot_be_saved_is_reported_and_not_kept', () async {
    final api = await server.ready();
    server.down = true;
    await start(api);
    server.store.broken = true;

    await expectLater(api.pause('s1'), throwsA(isA<TillStorageError>()));

    expect(api.status.value.pending, 1);
  });

  test('a_lost_till_file_is_reported_until_dismissed', () async {
    await server.store.write({'lost': true});
    final api = await server.ready();
    expect(api.status.value.lost, isTrue);

    await api.clearLost();

    expect(api.status.value.lost, isFalse);
  });

  test('an_owner_device_that_works_the_floor_sends_the_heartbeat', () async {
    server = FakeTill(role: Role.owner);
    final api = await server.ready();
    await api.tick();
    expect(server.heartbeats.last, isFalse);

    await start(api);
    await api.tick();

    expect(server.heartbeats.last, isTrue);
  });
}

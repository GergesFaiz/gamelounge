import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gl_api/gl_api.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const salesPath = '/api/v1/branches/${FakeBackend.branchId}/sales';
const shiftPath = '/api/v1/branches/${FakeBackend.branchId}/shifts/current';
const guidRe = r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$';

Json productJson(String id, String name, num price) => {'id': id, 'name': name, 'price': price, 'category': null, 'isActive': true};

Json saleOk(Json body, {num total = 35}) => {
      'id': body['saleId'], 'branchId': FakeBackend.branchId, 'total': total, 'paid': total, 'change': 0,
      'createdAtUtc': serverNow.toIso8601String(), 'lines': <Object>[],
    };

Future<void> openSheet(WidgetTester tester, List<Json> devices, {Role role = Role.cashier}) async {
  tester.view
    ..physicalSize = const Size(1000, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpFloor(tester, devices, role: role, routes: (b) {
    b.on('GET', '/api/v1/products', (_) => FakeResponse(200, [productJson('p1', 'Tea', 10), productJson('p2', 'Chips', 15)]));
  });
  if (role.canManage) {
    await tester.tap(find.byKey(const Key('nav-floor')));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(const Key('nav-quick-sale')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('quick-sale-sheet')), findsOneWidget);
}

/// Tea x2 + Chips x1 = 35 EGP.
Future<void> fillCart(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('qs-product-p1')));
  await tester.tap(find.byKey(const Key('qs-product-p1')));
  await tester.tap(find.byKey(const Key('qs-product-p2')));
  await tester.pumpAndSettle();
}

Future<void> payCash(WidgetTester tester, String cash) async {
  await tester.enterText(find.byKey(const Key('pay-cash')), cash);
  await tester.pump();
}

Future<void> confirm(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('quick-sale-confirm')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('pay_now_posts_one_sale_with_lines_and_payments', (tester) async {
    await openSheet(tester, [deviceJson('d1')]);
    backend.on('POST', salesPath, (r) => FakeResponse(201, saleOk(r.data as Json)));
    await fillCart(tester);

    await payCash(tester, '40');
    await confirm(tester);

    expect(backend.count('POST', salesPath), 1);
    final body = backend.lastBody('POST', salesPath)!;
    expect(body['saleId'], matches(RegExp(guidRe)));
    expect(body['lines'], [
      {'productId': 'p1', 'quantity': 2},
      {'productId': 'p2', 'quantity': 1},
    ]);
    expect(body['discount'], 0);
    expect(body['payments'], [
      {'method': 'Cash', 'amount': 40},
    ]);
    expect(find.byKey(const Key('quick-sale-sheet')), findsNothing);
  });

  testWidgets('retry_after_timeout_reuses_the_sale_id', (tester) async {
    await openSheet(tester, [deviceJson('d1')]);
    var calls = 0;
    backend.on('POST', salesPath, (r) {
      calls++;
      if (calls == 1) throw DioException.connectionError(requestOptions: r, reason: 'offline');
      return FakeResponse(201, saleOk(r.data as Json));
    });
    await fillCart(tester);
    await payCash(tester, '35');

    await confirm(tester);
    expect(find.byKey(const Key('quick-sale-sheet')), findsOneWidget);
    expect(find.byKey(const Key('quick-sale-error')), findsOneWidget);
    await confirm(tester);

    final ids = backend.requests.where((r) => r.path == salesPath).map((r) => (r.data as Json)['saleId']).toList();
    expect(ids, hasLength(2));
    expect(ids.last, ids.first);
    expect(find.byKey(const Key('quick-sale-sheet')), findsNothing);
  });

  testWidgets('sheet_cannot_be_dismissed_while_the_sale_is_in_flight', (tester) async {
    await openSheet(tester, [deviceJson('d1')]);
    final gate = Completer<void>();
    backend.on('POST', salesPath, (r) async {
      await gate.future;
      return FakeResponse(201, saleOk(r.data as Json));
    });
    await fillCart(tester);
    await payCash(tester, '35');
    await tester.tap(find.byKey(const Key('quick-sale-confirm')));
    await tester.pump();

    await tester.tapAt(const Offset(5, 5)); // the barrier
    await tester.pump();
    await tester.binding.handlePopRoute(); // system back
    await tester.pump();
    expect(find.byKey(const Key('quick-sale-sheet')), findsOneWidget);
    expect(find.byKey(const Key('quick-sale-close')), findsNothing);

    gate.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-sale-sheet')), findsNothing);
  });

  testWidgets('sheet_stays_when_retry_locked_and_the_retry_reuses_the_sale_id', (tester) async {
    await openSheet(tester, [deviceJson('d1')]);
    var calls = 0;
    backend.on('POST', salesPath, (r) {
      if (++calls == 1) throw DioException.connectionError(requestOptions: r, reason: 'offline');
      return FakeResponse(201, saleOk(r.data as Json));
    });
    await fillCart(tester);
    await payCash(tester, '35');
    await confirm(tester);
    expect(find.byKey(const Key('quick-sale-error')), findsOneWidget);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-sale-sheet')), findsOneWidget);
    expect(find.byKey(const Key('quick-sale-close')), findsNothing);

    await confirm(tester);

    final ids = backend.requests.where((r) => r.path == salesPath).map((r) => (r.data as Json)['saleId']).toList();
    expect(ids, hasLength(2));
    expect(ids.last, ids.first);
    expect(find.byKey(const Key('quick-sale-sheet')), findsNothing);
  });

  testWidgets('an_idle_sheet_closes_with_the_close_button_or_back_but_not_the_barrier', (tester) async {
    await openSheet(tester, [deviceJson('d1')]);

    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-sale-sheet')), findsOneWidget);

    await tester.tap(find.byKey(const Key('quick-sale-close')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('quick-sale-sheet')), findsNothing);
  });

  testWidgets('timeout_locks_the_sale_and_retry_sends_the_identical_body', (tester) async {
    await openSheet(tester, [deviceJson('d1')], role: Role.owner);
    var calls = 0;
    backend.on('POST', salesPath, (r) {
      calls++;
      if (calls == 1) throw DioException.connectionTimeout(requestOptions: r, timeout: const Duration(seconds: 1));
      return FakeResponse(201, saleOk(r.data as Json, total: 30));
    });
    await fillCart(tester);
    await tester.enterText(find.byKey(const Key('discount-field')), '5');
    await payCash(tester, '30');

    await confirm(tester);

    expect(find.byKey(const Key('quick-sale-error')), findsOneWidget);
    expect(tester.widget<TextField>(find.byKey(const Key('discount-field'))).enabled, isFalse);
    expect(tester.widget<TextField>(find.byKey(const Key('pay-cash'))).enabled, isFalse);
    await tester.tap(find.byKey(const Key('qs-product-p1')));
    await tester.tap(find.byKey(const Key('qs-remove-p2')), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('qs-line-p2')), findsOneWidget);

    await confirm(tester);

    final sent = backend.requests.where((r) => r.path == salesPath).map((r) => r.data).toList();
    expect(sent, hasLength(2));
    expect(sent.last, sent.first);
    expect(find.byKey(const Key('quick-sale-sheet')), findsNothing);
  });

  testWidgets('add_to_device_lists_only_running_or_paused_devices_and_adds_each_line', (tester) async {
    final started = serverNow.subtract(const Duration(minutes: 30));
    await openSheet(tester, [
      deviceJson('d1', status: 'Running', startedAt: started),
      deviceJson('d2', status: 'Paused', startedAt: started),
      deviceJson('d3'),
    ]);
    backend.on('POST', '/api/v1/sessions/s-d2/items', (r) => FakeResponse(200, <Object>[]));
    await fillCart(tester);

    await tester.tap(find.byKey(const Key('qs-mode-device')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('qs-device-d1')), findsOneWidget);
    expect(find.byKey(const Key('qs-device-d2')), findsOneWidget);
    expect(find.byKey(const Key('qs-device-d3')), findsNothing);

    await tester.tap(find.byKey(const Key('qs-device-d2')));
    await tester.pumpAndSettle();

    final bodies = backend.requests.where((r) => r.path == '/api/v1/sessions/s-d2/items').map((r) => r.data).toList();
    expect(bodies, [
      {'productId': 'p1', 'quantity': 2},
      {'productId': 'p2', 'quantity': 1},
    ]);
    expect(find.byKey(const Key('quick-sale-sheet')), findsNothing);
  });

  testWidgets('add_to_device_failure_removes_added_lines_so_retry_adds_only_the_rest', (tester) async {
    final started = serverNow.subtract(const Duration(minutes: 30));
    await openSheet(tester, [deviceJson('d1', status: 'Running', startedAt: started)]);
    var p2Calls = 0;
    backend.on('POST', '/api/v1/sessions/s-d1/items', (r) {
      final id = (r.data as Json)['productId'];
      if (id == 'p2' && ++p2Calls == 1) return FakeResponse(500, {'title': 'boom', 'status': 500});
      return FakeResponse(200, <Object>[]);
    });
    await fillCart(tester);
    await tester.tap(find.byKey(const Key('qs-mode-device')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('qs-device-d1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('quick-sale-error')), findsOneWidget);
    expect(find.byKey(const Key('qs-line-p1')), findsNothing);
    expect(find.byKey(const Key('qs-line-p2')), findsOneWidget);

    await tester.tap(find.byKey(const Key('qs-device-d1')));
    await tester.pumpAndSettle();

    final ids = backend.requests.where((r) => r.path == '/api/v1/sessions/s-d1/items').map((r) => (r.data as Json)['productId']).toList();
    expect(ids, ['p1', 'p2', 'p2']);
    expect(find.byKey(const Key('quick-sale-sheet')), findsNothing);
  });

  testWidgets('no_open_shift_shows_open_shift_prompt', (tester) async {
    await openSheet(tester, [deviceJson('d1')]);
    backend
      ..on('POST', salesPath, (_) => FakeResponse(409, {'title': 'Conflict', 'status': 409, 'detail': 'Open a shift before selling.'}))
      ..on('GET', shiftPath, (_) => FakeResponse(204));
    await fillCart(tester);

    await payCash(tester, '35');
    await confirm(tester);

    expect(find.byKey(const Key('open-shift-prompt')), findsOneWidget);
  });

  testWidgets('arabic_digits_in_paid_amount_are_parsed', (tester) async {
    await openSheet(tester, [deviceJson('d1')]);
    backend.on('POST', salesPath, (r) => FakeResponse(201, saleOk(r.data as Json)));
    await fillCart(tester);

    await payCash(tester, '٣٥٫٥٠');
    await confirm(tester);

    expect(backend.lastBody('POST', salesPath)!['payments'], [
      {'method': 'Cash', 'amount': 35.5},
    ]);
  });

  testWidgets('cashier_sees_no_discount_field', (tester) async {
    await openSheet(tester, [deviceJson('d1')]);
    await fillCart(tester);

    expect(find.byKey(const Key('discount-field')), findsNothing);
  });

  testWidgets('owner_discount_reduces_total_and_is_sent', (tester) async {
    await openSheet(tester, [deviceJson('d1')], role: Role.owner);
    backend.on('POST', salesPath, (r) => FakeResponse(201, saleOk(r.data as Json, total: 30)));
    await fillCart(tester);

    await tester.enterText(find.byKey(const Key('discount-field')), '5');
    await payCash(tester, '30');
    await confirm(tester);

    final body = backend.lastBody('POST', salesPath)!;
    expect(body['discount'], 5);
    expect(body['payments'], [
      {'method': 'Cash', 'amount': 30},
    ]);
  });
}

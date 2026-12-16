import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/features/orders/order_alert.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const ordersPath = '/api/v1/branches/${FakeBackend.branchId}/orders';
const billPath = '/api/v1/sessions/s-d1/bill';
const checkoutPath = '/api/v1/sessions/s-d1/checkout';
const itemsPath = '/api/v1/sessions/s-d1/items';

class RecordingAlert implements OrderAlert {
  final ids = <String>[];
  @override
  Future<void> newOrder(OrderDto order) async => ids.add(order.id);
}

Json orderJson(String id, {String status = 'Pending', String sessionId = 's-d1', String deviceId = 'd1'}) => {
      'id': id, 'deviceId': deviceId, 'deviceName': 'PS $deviceId', 'sessionId': sessionId, 'status': status, 'note': 'no sugar',
      'rejectReason': null, 'rejectNote': null, 'total': 30, 'createdAtUtc': serverNow.toIso8601String(), 'decidedAtUtc': null,
      'lines': [
        {'productId': 'p1', 'name': 'Tea', 'unitPrice': 10, 'quantity': 3},
      ],
    };

late RecordingAlert alert;
late List<Json> pending;

Future<void> pumpOrders(WidgetTester tester, {List<Json> initial = const [], int pendingOnD1 = 0, void Function(FakeBackend b)? routes}) async {
  tester.view
    ..physicalSize = const Size(1000, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  alert = RecordingAlert();
  pending = [...initial];
  await pumpFloor(
    tester,
    [deviceJson('d1', status: 'Running', startedAt: serverNow, pendingOrders: pendingOnD1)],
    routes: (b) {
      b.on('GET', ordersPath, (_) => FakeResponse(200, pending));
      routes?.call(b);
    },
    overrides: [orderAlertProvider.overrideWithValue(alert)],
  );
}

Finder navOrders() => find.byKey(const Key('nav-orders'));
Finder badgeText(String text) => find.descendant(of: navOrders(), matching: find.text(text));

Future<void> openPanel(WidgetTester tester) async {
  await tester.tap(navOrders());
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('orders-panel')), findsOneWidget);
}

void main() {
  testWidgets('new_order_push_shows_in_panel_and_badge_and_alerts_once', (tester) async {
    await pumpOrders(tester);
    expect(badgeText('١'), findsNothing);

    final order = OrderDto.fromJson(orderJson('o1'));
    rt.orders.add(order);
    rt.changes.add(DeviceStateDto.fromJson(deviceJson('d1', status: 'Running', startedAt: serverNow, pendingOrders: 1)));
    await tester.pumpAndSettle();

    expect(alert.ids, ['o1']);
    expect(badgeText('١'), findsOneWidget);
    expect(find.descendant(of: card('d1'), matching: find.text('١')), findsOneWidget);

    // The same order again (an update push, then a reload that lists it) does not alert again.
    rt.orders.add(order);
    pending = [orderJson('o1')];
    rt.set(ConnectionStatus.connected);
    await tester.pumpAndSettle();
    expect(alert.ids, ['o1']);

    await openPanel(tester);
    expect(find.byKey(const Key('order-o1')), findsOneWidget);
    expect(find.text('no sugar'), findsOneWidget);
  });

  testWidgets('an_order_push_alerts_on_the_dashboard_too', (tester) async {
    tester.view
      ..physicalSize = const Size(1000, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    alert = RecordingAlert();
    await pumpFloor(tester, [deviceJson('d1')], role: Role.owner, routes: (b) {
      b
        ..on('GET', ordersPath, (_) => FakeResponse(200, <Json>[]))
        ..on('GET', '/api/v1/reports/revenue', (_) => FakeResponse(200, {'rows': <Object>[], 'grandTotal': 0}))
        ..on('GET', '/api/v1/staff', (_) => FakeResponse(200, <Object>[]));
    }, overrides: [orderAlertProvider.overrideWithValue(alert)]);
    expect(find.byKey(const Key('dashboard-screen')), findsOneWidget);

    rt.orders.add(OrderDto.fromJson(orderJson('o1')));
    await tester.pumpAndSettle();

    expect(alert.ids, ['o1']);
  });

  testWidgets('order_card_shows_its_age_from_the_server_clock', (tester) async {
    final ar = lookupGlLocalizations(const Locale('ar'));
    await pumpOrders(tester, initial: [orderJson('o1')], pendingOnD1: 1);
    await openPanel(tester);
    String age() => tester.widget<Text>(find.byKey(const Key('order-age-o1'))).data!;
    expect(age(), ar.orderAgeNow);

    deviceNow = serverNow.add(const Duration(hours: 9)); // a wrong device clock must not matter
    mono = const Duration(minutes: 3);
    await tester.pump(const Duration(seconds: 1));

    expect(age(), ar.orderAgeMinutes('٣'));
  });

  testWidgets('a_decided_order_never_alerts', (tester) async {
    await pumpOrders(tester);

    rt.orders.add(OrderDto.fromJson(orderJson('o9', status: 'Accepted')));
    await tester.pumpAndSettle();

    expect(alert.ids, isEmpty);
  });

  testWidgets('accept_removes_it_from_the_panel', (tester) async {
    await pumpOrders(tester, initial: [orderJson('o1')], pendingOnD1: 1, routes: (b) {
      b.on('POST', '/api/v1/orders/o1/accept', (_) => FakeResponse(200, orderJson('o1', status: 'Accepted')));
    });
    await openPanel(tester);
    expect(find.byKey(const Key('order-o1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('order-accept-o1')));
    await tester.pumpAndSettle();

    expect(backend.count('POST', '/api/v1/orders/o1/accept'), 1);
    expect(find.byKey(const Key('order-o1')), findsNothing);
    expect(find.byKey(const Key('orders-empty')), findsOneWidget);
  });

  testWidgets('a_reconnect_during_a_hung_fetch_reloads_again_when_it_ends', (tester) async {
    final gate = Completer<void>();
    var calls = 0;
    await pumpOrders(tester, routes: (b) {
      b.on('GET', ordersPath, (_) async {
        final snapshot = [...pending]; // what the database held when this request read it
        if (++calls == 1) await gate.future;
        return FakeResponse(200, snapshot);
      });
    });
    expect(calls, 1);

    pending = [orderJson('o1')]; // placed after the hung fetch read the database, before the hub rejoined
    rt.set(ConnectionStatus.connected);
    await tester.pump(const Duration(milliseconds: 50)); // the floor reloads, and asks for the orders again, while the fetch hangs
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();

    expect(calls, 2);
    expect(alert.ids, ['o1']);
    expect(badgeText('١'), findsOneWidget);
  });

  testWidgets('a_push_after_a_failed_first_load_retries_the_load', (tester) async {
    var failing = true;
    await pumpOrders(tester, routes: (b) {
      b.on('GET', ordersPath, (_) => failing ? FakeResponse(404, {'title': 'Not Found', 'status': 404}) : FakeResponse(200, pending));
    });
    failing = false;
    pending = [orderJson('o1')];

    // No time passes, so only the push itself can bring the order in (not the provider's own retry timer).
    rt.orders.add(OrderDto.fromJson(orderJson('o1')));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 5));
    }

    expect(alert.ids, ['o1']);
    expect(badgeText('١'), findsOneWidget);
  });

  testWidgets('accept_answered_not_pending_reloads_the_panel_without_an_error', (tester) async {
    await pumpOrders(tester, initial: [orderJson('o1')], routes: (b) {
      b.on('POST', '/api/v1/orders/o1/accept', (_) {
        pending = []; // another till rejected it meanwhile
        return FakeResponse(409, {'title': 'Conflict', 'status': 409, 'code': 'notPending'});
      });
    });
    await openPanel(tester);

    await tester.tap(find.byKey(const Key('order-accept-o1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('order-o1')), findsNothing);
    expect(find.byKey(const Key('order-error')), findsNothing);
  });

  testWidgets('accept_answered_409_without_code_reloads_and_shows_the_error', (tester) async {
    await pumpOrders(tester, initial: [orderJson('o1')], routes: (b) {
      b.on('POST', '/api/v1/orders/o1/accept', (_) => FakeResponse(409, {'title': 'Conflict', 'status': 409}));
    });
    await openPanel(tester);
    final before = backend.count('GET', ordersPath);

    await tester.tap(find.byKey(const Key('order-accept-o1')));
    await tester.pumpAndSettle();

    expect(backend.count('GET', ordersPath), before + 1);
    expect(find.byKey(const Key('order-o1')), findsOneWidget);
    expect(find.byKey(const Key('order-error')), findsOneWidget);
  });

  testWidgets('reject_needs_a_reason_and_note_for_other', (tester) async {
    await pumpOrders(tester, initial: [orderJson('o1')], routes: (b) {
      b.on('POST', '/api/v1/orders/o1/reject', (_) => FakeResponse(200, orderJson('o1', status: 'Rejected')));
    });
    await openPanel(tester);
    await tester.tap(find.byKey(const Key('order-reject-o1')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const Key('reject-confirm'));
    bool enabled() => tester.widget<FilledButton>(find.descendant(of: confirm, matching: find.byType(FilledButton))).onPressed != null;

    expect(find.byKey(const Key('reject-sheet')), findsOneWidget);
    expect(enabled(), isFalse); // no reason yet

    await tester.tap(find.byKey(const Key('reject-reason-outOfStock')));
    await tester.pump();
    expect(enabled(), isTrue);

    await tester.tap(find.byKey(const Key('reject-reason-other')));
    await tester.pump();
    expect(enabled(), isFalse); // "other" needs a note

    await tester.enterText(find.byKey(const Key('reject-note')), 'closing soon');
    await tester.pump();
    expect(enabled(), isTrue);

    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', '/api/v1/orders/o1/reject'), {'reason': 'other', 'note': 'closing soon'});
    expect(find.byKey(const Key('order-o1')), findsNothing);
  });

  testWidgets('reject_note_is_limited_to_100_characters', (tester) async {
    await pumpOrders(tester, initial: [orderJson('o1')]);
    await openPanel(tester);
    await tester.tap(find.byKey(const Key('order-reject-o1')));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('reject-note')), 'x' * 150);

    expect(tester.widget<TextField>(find.byKey(const Key('reject-note'))).controller!.text.length, 100);
  });

  testWidgets('order_placed_while_disconnected_shows_after_reconnect', (tester) async {
    await pumpOrders(tester);
    rt.set(ConnectionStatus.reconnecting);
    await tester.pumpAndSettle();

    pending = [orderJson('o1')]; // placed while the hub was down: no push ever arrives
    expect(alert.ids, isEmpty);
    rt.set(ConnectionStatus.connected);
    await tester.pumpAndSettle();

    expect(alert.ids, ['o1']);
    expect(badgeText('١'), findsOneWidget);
  });

  testWidgets('order_placed_while_disconnected_shows_on_the_next_poll', (tester) async {
    await pumpOrders(tester);
    rt.set(ConnectionStatus.reconnecting);
    await tester.pump();

    pending = [orderJson('o1')];
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();

    expect(alert.ids, ['o1']);
    expect(badgeText('١'), findsOneWidget);
  });

  testWidgets('checkout_with_pending_orders_offers_to_decide_them', (tester) async {
    var itemsTotal = 0;
    await pumpOrders(tester, initial: [orderJson('o1'), orderJson('o2', sessionId: 's-other', deviceId: 'd2')], routes: (b) {
      b
        ..on('GET', billPath, (_) => FakeResponse(200, {
              'sessionId': 's-d1', 'timeCost': 0, 'itemsTotal': itemsTotal, 'discount': 0, 'total': itemsTotal, 'serverNowUtc': serverNow.toIso8601String(),
            }))
        ..on('POST', checkoutPath, (_) => FakeResponse(409, {'title': 'Conflict', 'status': 409, 'code': 'pendingOrders'}))
        ..on('POST', '/api/v1/orders/o1/accept', (_) {
          itemsTotal = 30; // the accepted lines are now on the bill
          return FakeResponse(200, orderJson('o1', status: 'Accepted'));
        });
    });
    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-checkout')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checkout-pending-orders')), findsNothing);

    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pumpAndSettle();

    expect(backend.count('POST', checkoutPath), 1);
    expect(find.byKey(const Key('checkout-pending-orders')), findsOneWidget);
    expect(find.byKey(const Key('order-o1')), findsOneWidget);
    expect(find.byKey(const Key('order-o2')), findsNothing); // another session's order
    expect(find.byKey(const Key('checkout-error')), findsNothing);

    await tester.tap(find.byKey(const Key('order-accept-o1')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('checkout-pending-orders')), findsNothing);
    expect(find.byKey(const Key('checkout-confirm')), findsOneWidget); // the cashier can retry
    expect(find.descendant(of: find.byKey(const Key('checkout-total')), matching: find.text(Money(3000).format('ar'))), findsOneWidget);
  });

  testWidgets('accepted_items_show_qr_mark_in_session_sheet', (tester) async {
    var accepted = false;
    await pumpOrders(tester, initial: [orderJson('o1')], routes: (b) {
      b
        ..on('GET', '/api/v1/products', (_) => FakeResponse(200, [
              {'id': 'p1', 'name': 'Tea', 'price': 10, 'category': null, 'isActive': true},
              {'id': 'p2', 'name': 'Chips', 'price': 15, 'category': null, 'isActive': true},
            ]))
        ..on('POST', '/api/v1/orders/o1/accept', (_) {
          accepted = true;
          return FakeResponse(200, orderJson('o1', status: 'Accepted'));
        })
        ..on('GET', itemsPath, (_) => FakeResponse(200, [
              if (accepted) {'productId': 'p1', 'name': 'Tea', 'unitPrice': 10, 'quantity': 3, 'fromOrder': true},
              {'productId': 'p2', 'name': 'Chips', 'unitPrice': 15, 'quantity': 1, 'fromOrder': false},
            ]));
    });
    await openPanel(tester);
    await tester.tap(find.byKey(const Key('order-accept-o1')));
    await tester.pumpAndSettle();
    Navigator.of(tester.element(find.byKey(const Key('orders-panel')))).pop();
    await tester.pumpAndSettle();

    // Opening the sheet is enough: nothing is added first.
    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-items')));
    await tester.pumpAndSettle();

    expect(backend.count('POST', itemsPath), 0);
    expect(find.byKey(const Key('qr-mark-p1')), findsOneWidget);
    expect(find.byKey(const Key('qr-mark-p2')), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('product-p1')), matching: find.text('×٣')), findsOneWidget);
  });
}

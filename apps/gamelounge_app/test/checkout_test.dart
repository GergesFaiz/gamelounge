import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const billPath = '/api/v1/sessions/s-d1/bill';
const checkoutPath = '/api/v1/sessions/s-d1/checkout';

String egp(int piasters) => Money(piasters).format('ar');

/// d1 has played one hour at 30 EGP/h and ordered 15 EGP of items: 45 EGP.
Future<void> openCheckout(WidgetTester tester, {Role role = Role.cashier}) async {
  await pumpFloor(tester, [deviceJson('d1', status: 'Running', startedAt: serverNow.subtract(const Duration(hours: 1)))], role: role);
  backend.on('GET', billPath, (_) => FakeResponse(200, {
        'sessionId': 's-d1', 'timeCost': 30, 'itemsTotal': 15, 'discount': 0, 'total': 45, 'serverNowUtc': serverNow.toIso8601String(),
      }));
  backend.on('POST', checkoutPath, (r) {
    final body = r.data as Json;
    final paid = (body['payments'] as List<dynamic>).fold<num>(0, (a, p) => a + ((p as Json)['amount'] as num));
    final total = 45 - (body['discount'] as num);
    return FakeResponse(200, {'sessionId': 's-d1', 'total': total, 'paid': paid, 'change': paid - total, 'closedAtUtc': serverNow.toIso8601String()});
  });
  if (role.canManage) await tester.tap(find.byKey(const Key('nav-floor')));
  await tester.pumpAndSettle();
  await tester.tap(card('d1'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('action-checkout')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('checkout-screen')), findsOneWidget);
}

Finder totalText(int piasters) => find.descendant(of: find.byKey(const Key('checkout-total')), matching: find.text(egp(piasters)));

Future<void> pay(WidgetTester tester, String cash) async {
  await tester.enterText(find.byKey(const Key('pay-cash')), cash);
  await tester.pump();
}

void main() {
  testWidgets('total_is_time_plus_items_minus_discount', (tester) async {
    await openCheckout(tester, role: Role.owner);
    expect(totalText(4500), findsOneWidget);

    await tester.enterText(find.byKey(const Key('discount-field')), '5');
    await tester.pump();

    expect(totalText(4000), findsOneWidget);
  });

  testWidgets('cashier_does_not_see_discount_field', (tester) async {
    await openCheckout(tester);

    expect(find.byKey(const Key('discount-field')), findsNothing);
    expect(totalText(4500), findsOneWidget);
  });

  testWidgets('paid_less_than_total_disables_confirm_and_shows_message', (tester) async {
    await openCheckout(tester);

    await pay(tester, '40');
    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('المدفوع أقل من الإجمالي'), findsOneWidget);
    expect(backend.count('POST', checkoutPath), 0);
  });

  testWidgets('cash_overpay_shows_change', (tester) async {
    await openCheckout(tester);

    await pay(tester, '50');

    expect(find.descendant(of: find.byKey(const Key('checkout-change')), matching: find.text(egp(500))), findsOneWidget);
  });

  testWidgets('amount_typed_with_arabic_digits_is_parsed', (tester) async {
    await openCheckout(tester);

    await pay(tester, '٤٥٫٥٠');
    expect(find.descendant(of: find.byKey(const Key('checkout-change')), matching: find.text(egp(50))), findsOneWidget);

    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', checkoutPath)!['payments'], [
      {'method': 'Cash', 'amount': 45.5},
    ]);
  });

  testWidgets('split_payment_sends_each_method', (tester) async {
    await openCheckout(tester);

    await tester.enterText(find.byKey(const Key('pay-instaPay')), '20');
    await pay(tester, '25');
    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', checkoutPath)!['payments'], [
      {'method': 'Cash', 'amount': 25},
      {'method': 'InstaPay', 'amount': 20},
    ]);
    expect(find.byKey(const Key('floor-screen')), findsOneWidget);
  });

  testWidgets('non_cash_over_total_is_refused', (tester) async {
    await openCheckout(tester);

    await tester.enterText(find.byKey(const Key('pay-wallet')), '50');
    await tester.pump();
    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pumpAndSettle();

    expect(find.text('الدفع الإلكتروني أكبر من الإجمالي'), findsOneWidget);
    expect(backend.count('POST', checkoutPath), 0);
  });

  testWidgets('no_open_shift_409_shows_open_shift_prompt', (tester) async {
    await openCheckout(tester);
    backend
      ..on('POST', checkoutPath, (_) => FakeResponse(409, {'title': 'Conflict', 'status': 409, 'detail': 'Open a shift before checking out.'}))
      ..on('GET', '/api/v1/branches/${FakeBackend.branchId}/shifts/current', (_) => FakeResponse(204));

    await pay(tester, '45');
    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('open-shift-prompt')), findsOneWidget);
  });

  testWidgets('token_expiry_during_submit_refreshes_and_keeps_entered_amounts', (tester) async {
    await openCheckout(tester);
    var calls = 0;
    backend
      ..on('POST', checkoutPath, (r) {
        calls++;
        if (calls == 1) return FakeResponse(401, {'title': 'Unauthorized', 'status': 401});
        return FakeResponse(200, {'sessionId': 's-d1', 'total': 45, 'paid': 50, 'change': 5, 'closedAtUtc': serverNow.toIso8601String()});
      })
      ..on('POST', '/api/v1/auth/refresh', (_) => FakeResponse(200, {'accessToken': 'a2', 'refreshToken': 'r2', 'expiresInSeconds': 900}));

    await pay(tester, '50');
    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pumpAndSettle();

    final bodies = backend.requests.where((r) => r.path == checkoutPath).map((r) => r.data).toList();
    expect(bodies, hasLength(2));
    expect(bodies.last, bodies.first);
    expect(backend.count('POST', '/api/v1/auth/refresh'), 1);
    expect(find.byKey(const Key('floor-screen')), findsOneWidget);
  });

  testWidgets('refresh_failure_returns_to_login_and_keeps_entered_amounts', (tester) async {
    await openCheckout(tester);
    backend
      ..on('POST', checkoutPath, (_) => FakeResponse(401, {'title': 'Unauthorized', 'status': 401}))
      ..on('POST', '/api/v1/auth/refresh', (_) => FakeResponse(401, {'title': 'Unauthorized', 'status': 401}));

    await pay(tester, '50');
    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('login-screen')), findsOneWidget);

    await tester.enterText(find.byKey(const Key('login-phone')), '01012345678');
    await tester.enterText(find.byKey(const Key('login-password')), 'secret');
    await tester.tap(find.byKey(const Key('login-submit')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('checkout-screen')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('pay-cash')), matching: find.text('50')), findsOneWidget);
  });

  testWidgets('confirm_tapped_twice_submits_once', (tester) async {
    await openCheckout(tester);
    final gate = Completer<void>();
    backend.on('POST', checkoutPath, (_) async {
      await gate.future;
      return FakeResponse(200, {'sessionId': 's-d1', 'total': 45, 'paid': 45, 'change': 0, 'closedAtUtc': serverNow.toIso8601String()});
    });

    await pay(tester, '45');
    await tester.tap(find.byKey(const Key('checkout-confirm')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('checkout-confirm')), warnIfMissed: false);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();

    expect(backend.count('POST', checkoutPath), 1);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'dashboard_test.dart' show ownerRoutes, inKpi;
import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const voidsPath = '/api/v1/reports/voids';
final ar = lookupGlLocalizations(const Locale('ar'));

Json voidsJson({int units = 3, int rejected = 2}) => {
      'rows': [
        {
          'kind': 'rejectedOrder', 'atUtc': '2026-12-13T19:00:00Z', 'deviceName': 'PS 5', 'byUserName': 'Mona',
          'items': [{'name': 'Tea', 'quantity': 2}], 'value': 20, 'reason': 'outOfStock', 'note': 'no sugar left',
        },
        {
          'kind': 'removedItem', 'atUtc': '2026-12-13T18:00:00Z', 'deviceName': 'PS 4', 'byUserName': 'Omar',
          'items': [{'name': 'Cola', 'quantity': 3}], 'value': 45.5, 'reason': null, 'note': null,
        },
      ],
      'removedUnits': units,
      'removedValue': 45.5,
      'rejectedOrders': rejected,
    };

void main() {
  testWidgets('voids_tab_lists_rows_with_reason', (tester) async {
    tester.view
      ..physicalSize = const Size(1000, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpFloor(tester, [deviceJson('d1')], role: Role.owner, routes: (b) {
      ownerRoutes(b);
      b.on('GET', voidsPath, (_) => FakeResponse(200, voidsJson()));
    });
    ProviderScope.containerOf(tester.element(find.byKey(const Key('dashboard-screen')))).read(routerProvider).go('/reports');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tab-voids')));
    await tester.pumpAndSettle();

    expect(backend.requests.lastWhere((r) => r.path == voidsPath).queryParameters, {'from': '2026-12-07', 'to': '2026-12-13'});
    final first = find.byKey(const Key('void-row-0'));
    expect(find.descendant(of: first, matching: find.text(ar.voidsRejectedOrder)), findsOneWidget);
    expect(find.descendant(of: first, matching: find.text('PS 5')), findsOneWidget);
    expect(find.descendant(of: first, matching: find.textContaining('Mona')), findsOneWidget);
    expect(find.descendant(of: first, matching: find.textContaining('Tea')), findsOneWidget);
    expect(find.descendant(of: first, matching: find.text(const Money(2000).format('ar'))), findsOneWidget);
    expect(find.descendant(of: first, matching: find.textContaining(ar.orderRejectReasonOutOfStock)), findsOneWidget);
    expect(find.descendant(of: first, matching: find.textContaining('no sugar left')), findsOneWidget);
    final second = find.byKey(const Key('void-row-1'));
    expect(find.descendant(of: second, matching: find.text(ar.voidsRemovedItem)), findsOneWidget);
    expect(find.descendant(of: second, matching: find.text(const Money(4550).format('ar'))), findsOneWidget);
    expect(tester.getTopLeft(first).dy, lessThan(tester.getTopLeft(second).dy));
  });

  testWidgets('voids_tab_lists_flagged_actions', (tester) async {
    tester.view
      ..physicalSize = const Size(1000, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await pumpFloor(tester, [deviceJson('d1')], role: Role.owner, routes: (b) {
      ownerRoutes(b);
      b.on('GET', voidsPath, (_) => FakeResponse(200, voidsJson()));
      b.on('GET', '/api/v1/reports/flags', (_) => FakeResponse(200, [
            {
              'atUtc': '2026-12-13T17:00:00Z', 'type': 'checkout', 'userName': 'Mona', 'outcome': 'applied',
              'flags': ['totalMismatch', 'clockSuspect'], 'detail': null,
            },
            {'atUtc': '2026-12-13T16:00:00Z', 'type': 'start', 'userName': 'Omar', 'outcome': 'rejected', 'flags': <String>[], 'detail': 'deviceBusy'},
          ]));
    });
    ProviderScope.containerOf(tester.element(find.byKey(const Key('dashboard-screen')))).read(routerProvider).go('/reports');
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('tab-voids')));
    await tester.pumpAndSettle();

    expect(find.text(ar.flagsTitle), findsOneWidget);
    final first = find.byKey(const Key('flag-row-0'));
    expect(find.descendant(of: first, matching: find.textContaining(ar.tillAction('checkout'))), findsOneWidget);
    expect(find.descendant(of: first, matching: find.textContaining('Mona')), findsOneWidget);
    expect(find.descendant(of: first, matching: find.textContaining(ar.tillFlag('totalMismatch'))), findsOneWidget);
    expect(find.descendant(of: first, matching: find.textContaining(ar.tillFlag('clockSuspect'))), findsOneWidget);
    final second = find.byKey(const Key('flag-row-1'));
    expect(find.descendant(of: second, matching: find.textContaining(ar.flagRejected)), findsOneWidget);
    expect(find.descendant(of: second, matching: find.textContaining(ar.errorDeviceBusy)), findsOneWidget);
  });

  testWidgets('dashboard_shows_today_voids_count', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')], role: Role.owner, routes: (b) {
      ownerRoutes(b);
      b.on('GET', voidsPath, (_) => FakeResponse(200, voidsJson(units: 3, rejected: 2)));
    });

    expect(backend.requests.lastWhere((r) => r.path == voidsPath).queryParameters, {'from': '2026-12-13', 'to': '2026-12-13'});
    expect(inKpi('kpi-voids', ar.voidsToday(5)), findsOneWidget);
  });
}

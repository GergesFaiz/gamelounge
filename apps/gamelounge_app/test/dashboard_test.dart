import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const revenuePath = '/api/v1/reports/revenue';

void ownerRoutes(FakeBackend b) => b
  ..on('GET', revenuePath, (r) => FakeResponse(200, {
        'rows': [
          {'key': '2026-12-12', 'total': 900, 'sessions': 9, 'sales': 0},
          {'key': '2026-12-13', 'total': 1250, 'sessions': 14, 'sales': 0},
        ],
        'grandTotal': 2150,
      }))
  ..on('GET', '/api/v1/staff', (_) => FakeResponse(200, [
        {'id': 'u1', 'name': 'Mona', 'phone': '01000000000', 'role': 'Cashier', 'monthlySalary': 6000, 'isActive': true},
      ]));

Finder inKpi(String key, String text) => find.descendant(of: find.byKey(Key(key)), matching: find.text(text));

void main() {
  testWidgets('shows_todays_revenue_from_report', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')], role: Role.owner, routes: ownerRoutes);

    expect(find.byKey(const Key('dashboard-screen')), findsOneWidget);
    final q = backend.requests.lastWhere((r) => r.path == revenuePath).queryParameters;
    expect(q, {'from': '2026-12-07', 'to': '2026-12-13', 'groupBy': 'day'});
    expect(inKpi('kpi-revenue', const Money(125000).format('ar')), findsOneWidget);
    expect(inKpi('kpi-cashier', 'Mona'), findsOneWidget);
    expect(find.byKey(const Key('revenue-sparkline')), findsOneWidget);
  });

  testWidgets('running_count_updates_on_push', (tester) async {
    await pumpFloor(tester, [deviceJson('d1'), deviceJson('d2', status: 'Running', startedAt: serverNow)], role: Role.owner, routes: ownerRoutes);
    expect(inKpi('kpi-running', '١'), findsOneWidget);

    rt.changes.add(DeviceStateDto.fromJson(deviceJson('d1', status: 'Running', startedAt: serverNow)));
    await tester.pump();

    expect(inKpi('kpi-running', '٢'), findsOneWidget);
  });

  testWidgets('branch_switcher_changes_floor', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')], role: Role.owner, routes: (b) {
      ownerRoutes(b);
      b
        ..on('GET', '/api/v1/branches', (_) => FakeResponse(200, [
              {'id': FakeBackend.branchId, 'name': 'Main'},
              {'id': 'branch-2', 'name': 'Downtown'},
            ]))
        ..on('GET', '/api/v1/branches/branch-2/floor', (_) => FakeResponse(200, {
              'serverNowUtc': serverNow.toIso8601String(),
              'devices': [deviceJson('x9')],
            }))
        ..on('GET', '/api/v1/branches/branch-2/shifts/current', (_) => FakeResponse(204));
    });
    expect(find.byKey(const Key('device-d1')), findsOneWidget);

    await tester.tap(find.byKey(const Key('branch-switcher')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Downtown').last);
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('device-x9')), findsOneWidget);
    expect(find.byKey(const Key('device-d1')), findsNothing);
    expect(rt.joined, contains('branch-2'));
  });

  testWidgets('cashier_role_cannot_reach_dashboard', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);

    ProviderScope.containerOf(tester.element(find.byKey(const Key('floor-screen')))).read(routerProvider).go('/dashboard');
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-screen')), findsNothing);
    expect(find.byKey(const Key('floor-screen')), findsOneWidget);
  });

  testWidgets('owner_can_go_from_floor_back_to_dashboard', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')], role: Role.owner, routes: ownerRoutes);
    await tester.tap(find.byKey(const Key('nav-floor')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('floor-screen')), findsOneWidget);

    await tester.tap(find.byKey(const Key('nav-dashboard')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('dashboard-screen')), findsOneWidget);
  });

  testWidgets('cashier_floor_has_no_dashboard_button', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);

    expect(find.byKey(const Key('nav-dashboard')), findsNothing);
  });
}

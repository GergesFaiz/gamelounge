import 'package:flutter_test/flutter_test.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const revenuePath = '/api/v1/reports/revenue';

Json reportFor(Map<String, dynamic> q) => switch (q['groupBy']) {
      'deviceKind' => {
          'rows': [
            {'key': 'Ps5', 'total': 700, 'sessions': 7, 'sales': 0},
            {'key': 'Billiard', 'total': 300, 'sessions': 3, 'sales': 0},
          ],
          'grandTotal': 1000,
        },
      'paymentMethod' => {
          'rows': [
            {'key': 'Cash', 'total': 800, 'sessions': 9, 'sales': 0},
            {'key': 'InstaPay', 'total': 200, 'sessions': 1, 'sales': 0},
          ],
          'grandTotal': 1000,
        },
      _ => {
          'rows': [
            {'key': '2026-12-12', 'total': 400, 'sessions': 4, 'sales': 0},
            {'key': '2026-12-13', 'total': 600, 'sessions': 6, 'sales': 0},
          ],
          'grandTotal': 1000,
        },
    };

Future<void> openReports(WidgetTester tester, {bool empty = false}) async {
  await pumpFloor(tester, [deviceJson('d1')], role: Role.owner, routes: (b) => b
    ..on('GET', revenuePath, (r) => FakeResponse(200, empty ? {'rows': <Object>[], 'grandTotal': 0} : reportFor(r.queryParameters)))
    ..on('GET', '/api/v1/reports/shifts', (_) => FakeResponse(200, <Object>[]))
    ..on('GET', '/api/v1/staff', (_) => FakeResponse(200, <Object>[])));
  await tester.tap(find.byKey(const Key('nav-reports')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('reports-screen')), findsOneWidget);
}

Map<String, dynamic> lastRevenueQuery() => backend.requests.lastWhere((r) => r.path == revenuePath).queryParameters;

void main() {
  testWidgets('range_is_inclusive_and_sent_as_local_dates', (tester) async {
    await openReports(tester);
    expect(lastRevenueQuery(), {'from': '2026-12-07', 'to': '2026-12-13', 'groupBy': 'day'});

    await tester.tap(find.byKey(const Key('range-month')));
    await tester.pumpAndSettle();
    expect(lastRevenueQuery(), {'from': '2026-12-01', 'to': '2026-12-13', 'groupBy': 'day'});

    await tester.tap(find.byKey(const Key('range-today')));
    await tester.pumpAndSettle();
    expect(lastRevenueQuery(), {'from': '2026-12-13', 'to': '2026-12-13', 'groupBy': 'day'});
    expect(find.descendant(of: find.byKey(const Key('reports-total')), matching: find.text(const Money(100000).format('ar'))), findsOneWidget);
  });

  testWidgets('tab_switch_changes_groupBy_param', (tester) async {
    await openReports(tester);

    await tester.tap(find.byKey(const Key('tab-deviceKind')));
    await tester.pumpAndSettle();
    expect(lastRevenueQuery()['groupBy'], 'deviceKind');
    expect(find.text('بلياردو'), findsOneWidget);

    await tester.tap(find.byKey(const Key('tab-paymentMethod')));
    await tester.pumpAndSettle();
    expect(lastRevenueQuery()['groupBy'], 'paymentMethod');
    expect(find.text('إنستاباي'), findsOneWidget);
  });

  testWidgets('empty_range_shows_empty_state', (tester) async {
    await openReports(tester, empty: true);

    expect(find.byKey(const Key('reports-empty')), findsOneWidget);
  });

  testWidgets('shifts_tab_lists_closed_shifts', (tester) async {
    await openReports(tester);
    backend.on('GET', '/api/v1/reports/shifts', (_) => FakeResponse(200, [
          {'shiftId': 'sh1', 'openingCash': 200, 'expectedCash': 500, 'countedCash': 480, 'difference': -20, 'paymentsByMethod': {'Cash': 300}},
        ]));

    await tester.tap(find.byKey(const Key('tab-shifts')));
    await tester.pumpAndSettle();

    expect(find.descendant(of: find.byKey(const Key('shift-row-sh1')), matching: find.text(const Money(-2000).format('ar'))), findsOneWidget);
  });
}

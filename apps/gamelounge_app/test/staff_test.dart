import 'package:flutter_test/flutter_test.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const payrollPath = '/api/v1/staff/u2/payroll';

/// Salary 3000, 2 absent days at 100/day, 500 in advances: 2300 left.
Json payrollJson({int absent = 2, List<Json>? attendance}) => {
      'month': '2026-12', 'monthlySalary': 3000, 'absentDays': absent, 'dailyRate': 100, 'absenceDeduction': absent * 100,
      'advancesTotal': 500, 'remaining': 3000 - absent * 100 - 500,
      'attendance': attendance ??
          [
            {'id': 'a1', 'userId': 'u2', 'date': '2026-12-03', 'status': 'Absent', 'checkIn': null, 'checkOut': null},
            {'id': 'a2', 'userId': 'u2', 'date': '2026-12-08', 'status': 'Absent', 'checkIn': null, 'checkOut': null},
          ],
      'advances': [
        {'id': 'v1', 'userId': 'u2', 'amount': 500, 'note': null, 'date': '2026-12-05', 'shiftId': null},
      ],
    };

void staffRoutes(FakeBackend b) => b
  ..on('GET', '/api/v1/reports/revenue', (_) => FakeResponse(200, {'rows': <Object>[], 'grandTotal': 0}))
  ..on('GET', '/api/v1/staff', (_) => FakeResponse(200, [
        {'id': 'u2', 'name': 'Karim', 'phone': '01011111111', 'role': 'Cashier', 'monthlySalary': 3000, 'isActive': true},
      ]))
  ..on('GET', payrollPath, (_) => FakeResponse(200, payrollJson()));

Finder inKey(String key, String text) => find.descendant(of: find.byKey(Key(key)), matching: find.text(text));

Future<void> openStaff(WidgetTester tester, {Role role = Role.owner}) async {
  await pumpFloor(tester, [deviceJson('d1')], role: role, routes: staffRoutes);
  await tester.tap(find.byKey(const Key('nav-staff')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('staff-list-screen')), findsOneWidget);
}

Future<void> openKarim(WidgetTester tester) async {
  await openStaff(tester);
  await tester.tap(find.byKey(const Key('staff-u2')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('staff-detail-screen')), findsOneWidget);
}

void main() {
  testWidgets('payroll_card_shows_remaining_2300_for_fixture', (tester) async {
    await openStaff(tester);
    expect(inKey('staff-u2', const Money(230000).format('ar')), findsOneWidget);

    await tester.tap(find.byKey(const Key('staff-u2')));
    await tester.pumpAndSettle();

    expect(backend.requests.lastWhere((r) => r.path == payrollPath).queryParameters, {'month': '2026-12'});
    expect(inKey('payroll-remaining', const Money(230000).format('ar')), findsOneWidget);
    expect(inKey('payroll-deduction', const Money(20000).format('ar')), findsOneWidget);
  });

  testWidgets('marking_absent_updates_deduction', (tester) async {
    await openKarim(tester);
    backend.on('POST', '/api/v1/staff/u2/attendance', (r) {
      backend.on('GET', payrollPath, (_) => FakeResponse(200, payrollJson(absent: 3)));
      return FakeResponse(200, {'id': 'a3', 'userId': 'u2', 'date': '2026-12-10', 'status': 'Absent', 'checkIn': null, 'checkOut': null});
    });

    await tester.ensureVisible(find.byKey(const Key('day-10')));
    await tester.tap(find.byKey(const Key('day-10')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', '/api/v1/staff/u2/attendance'), {'date': '2026-12-10', 'status': 'Absent'});
    expect(inKey('payroll-deduction', const Money(30000).format('ar')), findsOneWidget);
  });

  testWidgets('tapping_an_absent_day_marks_it_present', (tester) async {
    await openKarim(tester);
    backend.on('POST', '/api/v1/staff/u2/attendance', (_) =>
        FakeResponse(200, {'id': 'a1', 'userId': 'u2', 'date': '2026-12-03', 'status': 'Present', 'checkIn': null, 'checkOut': null}));

    await tester.ensureVisible(find.byKey(const Key('day-3')));
    await tester.tap(find.byKey(const Key('day-3')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', '/api/v1/staff/u2/attendance'), {'date': '2026-12-03', 'status': 'Present'});
  });

  testWidgets('advance_from_drawer_without_shift_shows_message', (tester) async {
    await openKarim(tester);
    backend.on('POST', '/api/v1/staff/u2/advances', (_) =>
        FakeResponse(409, {'title': 'Conflict', 'status': 409, 'detail': 'No open shift in this branch.'}));

    await tester.tap(find.byKey(const Key('advance-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('advance-amount')), '٢٠٠');
    await tester.tap(find.byKey(const Key('advance-from-drawer')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('advance-submit')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', '/api/v1/staff/u2/advances'),
        {'amount': 200, 'note': null, 'payFromDrawer': true, 'branchId': FakeBackend.branchId});
    expect(find.text('مفيش وردية مفتوحة في الفرع. افتح وردية أو ادفع السلفة من برّه الدرج'), findsOneWidget);
  });

  testWidgets('owner_sees_create_staff_button', (tester) async {
    await openStaff(tester);

    expect(find.byKey(const Key('add-staff')), findsOneWidget);
  });

  testWidgets('manager_cannot_create_staff_account_button_hidden', (tester) async {
    await openStaff(tester, role: Role.manager);

    expect(find.byKey(const Key('add-staff')), findsNothing);
  });
}

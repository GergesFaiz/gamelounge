import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const currentPath = '/api/v1/branches/${FakeBackend.branchId}/shifts/current';
const openPath = '/api/v1/branches/${FakeBackend.branchId}/shifts/open';

Json shiftJson({num expected = 500}) => {
      'id': 'sh1', 'branchId': FakeBackend.branchId, 'openedByUserId': 'u1', 'openedAtUtc': serverNow.toIso8601String(),
      'openingCash': 200, 'expectedCash': expected, 'closedAtUtc': null,
    };

Future<void> openShiftScreen(WidgetTester tester, {List<Json>? devices}) async {
  await pumpFloor(tester, devices ?? [deviceJson('d1')], routes: (b) => b.on('GET', currentPath, (_) => FakeResponse(200, shiftJson())));
  await tester.tap(find.byKey(const Key('nav-shift')));
  await tester.pumpAndSettle();
  expect(find.byKey(const Key('shift-screen')), findsOneWidget);
}

void main() {
  for (final (lang, expected) in [('ar', Icons.chevron_left_rounded), ('en', Icons.chevron_right_rounded)]) {
    testWidgets('shift_bar_chevron_points_forward_$lang', (tester) async {
      await pumpFloor(tester, [deviceJson('d1')], overrides: [appLocaleProvider.overrideWithValue(Locale(lang))]);
      final bar = find.byKey(const Key('shift-bar'));
      expect(find.descendant(of: bar, matching: find.byIcon(expected)), findsOneWidget);
    });
  }

  testWidgets('floor_shows_open_shift_prompt_when_none', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')], routes: (b) => b.on('GET', currentPath, (_) => FakeResponse(204)));
    backend
      ..on('GET', currentPath, (_) => FakeResponse(204))
      ..on('POST', openPath, (_) => FakeResponse(201, shiftJson(expected: 200)));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('floor-open-shift')), findsOneWidget);

    await tester.tap(find.byKey(const Key('open-shift-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('opening-cash')), '٢٠٠');
    backend.on('GET', currentPath, (_) => FakeResponse(200, shiftJson(expected: 200)));
    await tester.tap(find.byKey(const Key('open-shift-submit')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', openPath), {'openingCash': 200});
    expect(find.byKey(const Key('floor-open-shift')), findsNothing);
    expect(find.byKey(const Key('shift-bar')), findsOneWidget);
  });

  testWidgets('close_with_running_session_shows_blocking_message_409', (tester) async {
    await openShiftScreen(tester, devices: [deviceJson('d1', status: 'Running', startedAt: serverNow)]);
    backend.on('POST', '/api/v1/shifts/sh1/close', (_) => FakeResponse(409, {
          'title': 'Conflict', 'status': 409, 'detail': 'Check out all running and paused sessions before closing the shift.',
        }));

    await tester.tap(find.byKey(const Key('close-shift-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('counted-cash')), '500');
    await tester.tap(find.byKey(const Key('close-shift-submit')));
    await tester.pumpAndSettle();

    expect(find.text('لازم تحاسب كل الأجهزة الشغالة قبل قفل الوردية'), findsOneWidget);
  });

  testWidgets('close_shows_difference_counted_minus_expected', (tester) async {
    await openShiftScreen(tester);
    backend.on('POST', '/api/v1/shifts/sh1/close', (r) => FakeResponse(200, {
          'shiftId': 'sh1', 'openingCash': 200, 'expectedCash': 500, 'countedCash': (r.data as Json)['countedCash'],
          'difference': ((r.data as Json)['countedCash'] as num) - 500, 'paymentsByMethod': {'Cash': 300},
        }));

    await tester.tap(find.byKey(const Key('close-shift-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('counted-cash')), '480');
    await tester.tap(find.byKey(const Key('close-shift-submit')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', '/api/v1/shifts/sh1/close'), {'countedCash': 480});
    expect(
      find.descendant(of: find.byKey(const Key('shift-difference')), matching: find.text(const Money(-2000).format('ar'))),
      findsOneWidget,
    );
  });

  testWidgets('dismissing_the_summary_still_shows_the_shift_closed', (tester) async {
    await openShiftScreen(tester);
    backend.on('POST', '/api/v1/shifts/sh1/close', (r) => FakeResponse(200, {
          'shiftId': 'sh1', 'openingCash': 200, 'expectedCash': 500, 'countedCash': 500, 'difference': 0, 'paymentsByMethod': {'Cash': 300},
        }));
    await tester.tap(find.byKey(const Key('close-shift-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('counted-cash')), '500');
    backend.on('GET', currentPath, (_) => FakeResponse(204)); // the server now has no open shift
    await tester.tap(find.byKey(const Key('close-shift-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('shift-summary')), findsOneWidget);

    Navigator.of(tester.element(find.byKey(const Key('shift-summary')))).pop(); // drag down / tap outside
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('close-shift-button')), findsNothing);
    expect(find.byKey(const Key('open-shift-button')), findsOneWidget);
  });

  testWidgets('expense_requires_positive_amount_and_note', (tester) async {
    await openShiftScreen(tester);
    backend.on('POST', '/api/v1/shifts/sh1/drawer-entries', (_) => FakeResponse(201, shiftJson(expected: 450)));

    await tester.tap(find.byKey(const Key('expense-button')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('expense-amount')), '0');
    await tester.tap(find.byKey(const Key('expense-submit')));
    await tester.pumpAndSettle();

    expect(find.text('المبلغ لازم يكون أكبر من صفر'), findsOneWidget);
    expect(find.text('اكتب سبب المصروف'), findsOneWidget);
    expect(backend.count('POST', '/api/v1/shifts/sh1/drawer-entries'), 0);

    await tester.enterText(find.byKey(const Key('expense-amount')), '٥٠');
    await tester.enterText(find.byKey(const Key('expense-note')), 'شاي وسكر');
    await tester.tap(find.byKey(const Key('expense-submit')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', '/api/v1/shifts/sh1/drawer-entries'), {'kind': 'Expense', 'amount': 50, 'note': 'شاي وسكر'});
  });
}

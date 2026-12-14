import 'package:flutter_test/flutter_test.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers.dart';

void main() {
  testWidgets('device_card_shows_elapsed_as_hh_mm_ss', (tester) async {
    await tester.pumpWidget(wrap(
      const DeviceCard(
        name: 'PS5-1',
        kind: DeviceKind.ps5,
        state: DeviceVisualState.running,
        elapsed: Duration(hours: 1, minutes: 2, seconds: 3),
        accrued: Money(2100),
      ),
      locale: const Locale('en'),
    ));

    expect(find.text('01:02:03'), findsOneWidget);
    expect(find.text('21.00 EGP'), findsOneWidget);
    expect(find.text('Running'), findsOneWidget);
  });

  testWidgets('device_card_in_arabic_uses_arabic_digits_and_label', (tester) async {
    await tester.pumpWidget(wrap(const DeviceCard(
      name: 'PS5-1',
      kind: DeviceKind.ps5,
      state: DeviceVisualState.paused,
      elapsed: Duration(minutes: 5),
    )));

    expect(find.text('٠٠:٠٥:٠٠'), findsOneWidget);
    expect(find.text('متوقف مؤقتًا'), findsOneWidget);
    expect(Directionality.of(tester.element(find.byType(DeviceCard))), TextDirection.rtl);
  });

  testWidgets('device_card_shows_pending_orders_badge', (tester) async {
    await tester.pumpWidget(wrap(const DeviceCard(
      name: 'PS5-1',
      kind: DeviceKind.ps5,
      state: DeviceVisualState.running,
      pendingOrders: 2,
    )));
    expect(find.byKey(const Key('device-pending-orders')), findsOneWidget);
    expect(find.text('٢'), findsOneWidget);

    await tester.pumpWidget(wrap(const DeviceCard(
      name: 'PS5-1',
      kind: DeviceKind.ps5,
      state: DeviceVisualState.running,
    )));
    expect(find.byKey(const Key('device-pending-orders')), findsNothing);
  });

  testWidgets('available_card_has_no_timer_and_is_tappable', (tester) async {
    var taps = 0;
    await tester.pumpWidget(wrap(DeviceCard(
      name: 'PC-2',
      kind: DeviceKind.pc,
      state: DeviceVisualState.available,
      onTap: () => taps++,
    )));

    expect(find.byKey(const Key('device-elapsed')), findsNothing);
    await tester.tap(find.byType(DeviceCard));
    expect(taps, 1);
  });

  testWidgets('amount_pad_emits_money_for_arabic_digits', (tester) async {
    Money? last;
    var calls = 0;
    await tester.pumpWidget(wrap(AmountPad(onChanged: (m) {
      last = m;
      calls++;
    })));

    await tester.enterText(find.byType(TextField), '٣٥٫٥');
    expect(last, const Money(3550));

    await tester.enterText(find.byType(TextField), 'abc');
    expect(last, isNull);
    expect(calls, 2);
  });

  testWidgets('amount_pad_keys_build_an_amount', (tester) async {
    Money? last;
    await tester.pumpWidget(wrap(AmountPad(onChanged: (m) => last = m), locale: const Locale('en')));

    for (final k in ['1', '2', '.', '5']) {
      await tester.tap(find.byKey(Key('amount-key-$k')));
    }
    expect(last, const Money(1250));

    await tester.tap(find.byKey(const Key('amount-key-backspace')));
    expect(last, isNull); // "12." is not an amount yet
    await tester.tap(find.byKey(const Key('amount-key-backspace')));
    expect(last, const Money(1200));
  });

  testWidgets('money_text_follows_locale', (tester) async {
    await tester.pumpWidget(wrap(const MoneyText(Money(3550))));
    expect(find.text('٣٥٫٥٠ ج.م'), findsOneWidget);
  });
}

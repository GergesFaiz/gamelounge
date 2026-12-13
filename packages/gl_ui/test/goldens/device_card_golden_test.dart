@Tags(['golden'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers.dart';

/// Golden bytes differ by platform: these run on Linux (CI ubuntu) only.
void main() {
  setUpAll(loadBundledFont);

  for (final locale in const [Locale('ar'), Locale('en')]) {
    testWidgets('device_card_states_${locale.languageCode}', (tester) async {
      tester.view.physicalSize = const Size(960, 300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(wrap(
        const Padding(
          padding: EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(child: DeviceCard(name: 'PS5-1', kind: DeviceKind.ps5, state: DeviceVisualState.available)),
              SizedBox(width: 12),
              Expanded(
                child: DeviceCard(
                  name: 'PS5-2',
                  kind: DeviceKind.ps5,
                  state: DeviceVisualState.running,
                  elapsed: Duration(hours: 1, minutes: 12, seconds: 5),
                  accrued: Money(2500),
                ),
              ),
              SizedBox(width: 12),
              Expanded(
                child: DeviceCard(
                  name: 'PC-1',
                  kind: DeviceKind.pc,
                  state: DeviceVisualState.paused,
                  elapsed: Duration(minutes: 40),
                  accrued: Money(1400),
                ),
              ),
              SizedBox(width: 12),
              Expanded(child: DeviceCard(name: 'Billiard', kind: DeviceKind.billiard, state: DeviceVisualState.disabled)),
            ],
          ),
        ),
        locale: locale,
      ));

      await expectLater(find.byType(Row).first, matchesGoldenFile('device_card_${locale.languageCode}.png'));
    });
  }
}

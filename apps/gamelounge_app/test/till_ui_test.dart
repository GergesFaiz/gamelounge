import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gamelounge_app/features/floor/floor_controller.dart';
import 'package:gamelounge_app/offline/till_status_bar.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/fake_till.dart';

final ar = lookupGlLocalizations(const Locale('ar'));
const bar = Key('till-bar');

Future<ProviderContainer> pumpTill(WidgetTester tester, FakeTill server) async {
  await server.tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
  await pumpApp(
    tester,
    server.backend,
    tokens: server.tokens,
    overrides: [
      localStoreProvider.overrideWithValue(server.store),
      floorRealtimeFactoryProvider.overrideWithValue(FakeRealtime.new),
      deviceClockProvider.overrideWithValue(() => server.deviceNow),
      monotonicClockProvider.overrideWithValue(() => server.monotonic),
    ],
  );
  return ProviderScope.containerOf(tester.element(find.byKey(const Key('floor-screen'))));
}

Future<void> startSession(WidgetTester tester, ProviderContainer app) async {
  final started = app.read(apiProvider).startSession(deviceId: 'd1', sessionId: 's1', mode: DeviceMode.single, controllers: 2);
  await tester.pumpAndSettle();
  await started;
}

DeviceStatus statusOfD1(ProviderContainer app) => app.read(floorControllerProvider(FakeBackend.branchId)).value!.devices.first.status;

Future<void> tick(WidgetTester tester) async {
  await tester.pump(tillTickInterval);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('the_bar_shows_offline_and_the_waiting_count_and_hides_when_all_sent', (tester) async {
    final server = FakeTill();
    final app = await pumpTill(tester, server);
    expect(find.byKey(bar), findsNothing);

    server.down = true;
    await startSession(tester, app);

    expect(find.text(ar.tillOffline(1)), findsOneWidget);
    expect(statusOfD1(app), DeviceStatus.running);

    server.down = false;
    await tick(tester);

    expect(find.byKey(bar), findsNothing);
    expect(server.received.single['type'], 'start');
  });

  testWidgets('the_floor_reloads_after_a_sync_and_a_refused_action_is_listed_until_cleared', (tester) async {
    final server = FakeTill();
    final app = await pumpTill(tester, server);
    server.down = true;
    await startSession(tester, app);

    server.down = false;
    server.refuse['start'] = 'deviceBusy';
    await tick(tester);

    expect(statusOfD1(app), DeviceStatus.available);
    await tester.tap(find.text(ar.tillFailed(1)));
    await tester.pumpAndSettle();
    expect(find.textContaining(ar.tillAction('start')), findsOneWidget);
    expect(find.textContaining(ar.errorDeviceBusy), findsOneWidget);

    await tester.tap(find.byKey(const Key('till-clear-failed')));
    await tester.pumpAndSettle();
    expect(find.byKey(bar), findsNothing);
  });

  testWidgets('the_bar_is_read_out_not_hidden_behind_the_page', (tester) async {
    final semantics = tester.ensureSemantics();
    final server = FakeTill();
    final app = await pumpTill(tester, server);
    server.down = true;
    await startSession(tester, app);

    expect(find.semantics.byLabel(ar.tillOffline(1)), findsOne);
    semantics.dispose();
  });

  testWidgets('logout_with_a_queue_shows_why', (tester) async {
    final server = FakeTill();
    final app = await pumpTill(tester, server);
    server.down = true;
    await startSession(tester, app);

    await tester.tap(find.byKey(const Key('logout-button')));
    await tester.pumpAndSettle();

    expect(find.text(ar.tillLogoutBlocked), findsOneWidget);
    expect(find.byKey(const Key('floor-screen')), findsOneWidget);
  });
}

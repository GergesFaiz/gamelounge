import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gamelounge_app/features/qr/qr_codes_screen.dart';
import 'package:gamelounge_app/features/qr/qr_sheet_pdf.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

const devicesPath = '/api/v1/branches/${FakeBackend.branchId}/devices';
const codesPath = '/api/v1/branches/${FakeBackend.branchId}/order-codes';
const pausePath = '/api/v1/branches/${FakeBackend.branchId}/qr-ordering';

final ar = lookupGlLocalizations(const Locale('ar'));

Json deviceRow(String id, {bool active = true}) => {
      'id': id, 'branchId': FakeBackend.branchId, 'name': 'PS $id', 'kind': 'Ps5', 'isActive': active,
      'singleRatePerHour': 30, 'multiRatePerHour': 40,
    };

Json codeJson(String deviceId, String code) => {'deviceId': deviceId, 'deviceName': 'PS $deviceId', 'code': code, 'url': 'https://x.test/o/$code'};

Future<void> openQr(WidgetTester tester, {Role role = Role.owner, bool paused = false, List<Json> codes = const [], List<Override> overrides = const []}) async {
  tester.view
    ..physicalSize = const Size(1000, 2400)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpFloor(tester, [deviceJson('d1')], role: role, routes: (b) {
    b
      ..on('GET', '/api/v1/branches', (_) => FakeResponse(200, [
            {'id': FakeBackend.branchId, 'name': 'Main', 'qrOrderingPaused': paused},
          ]))
      ..on('GET', devicesPath, (_) => FakeResponse(200, [deviceRow('d1'), deviceRow('d2'), deviceRow('d3', active: false)]))
      ..on('GET', codesPath, (_) => FakeResponse(200, codes));
  }, overrides: overrides);
  ProviderScope.containerOf(tester.element(find.byType(Scaffold).first)).read(routerProvider).go('/qr');
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('cashier_cannot_open_qr_screen', (tester) async {
    await openQr(tester, role: Role.cashier);

    expect(find.byKey(const Key('qr-screen')), findsNothing);
    expect(find.byKey(const Key('floor-screen')), findsOneWidget);
  });

  testWidgets('lists_active_devices_with_their_code_state', (tester) async {
    await openQr(tester, codes: [codeJson('d1', 'abc')]);

    expect(find.byKey(const Key('qr-screen')), findsOneWidget);
    expect(find.byKey(const Key('qr-image-d1')), findsOneWidget);
    expect(find.byKey(const Key('qr-rotate-d1')), findsOneWidget);
    expect(find.byKey(const Key('qr-create-d2')), findsOneWidget);
    expect(find.text(ar.qrNoCode), findsOneWidget);
    expect(find.byKey(const Key('qr-create-d3')), findsNothing);
  });

  testWidgets('rotate_asks_first_then_calls_api', (tester) async {
    await openQr(tester, codes: [codeJson('d1', 'abc')]);
    backend.on('POST', '/api/v1/devices/d1/order-code', (_) => FakeResponse(200, codeJson('d1', 'new')));

    await tester.tap(find.byKey(const Key('qr-rotate-d1')));
    await tester.pumpAndSettle();
    expect(find.text(ar.qrRotateConfirm), findsOneWidget);
    expect(backend.count('POST', '/api/v1/devices/d1/order-code'), 0);

    await tester.tap(find.text(ar.back)); // declined
    await tester.pumpAndSettle();
    expect(backend.count('POST', '/api/v1/devices/d1/order-code'), 0);

    await tester.tap(find.byKey(const Key('qr-rotate-d1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('qr-rotate-confirm')));
    await tester.pumpAndSettle();
    expect(backend.count('POST', '/api/v1/devices/d1/order-code'), 1);
  });

  testWidgets('create_calls_api_without_asking', (tester) async {
    await openQr(tester);
    backend.on('POST', '/api/v1/devices/d2/order-code', (_) => FakeResponse(200, codeJson('d2', 'fresh')));

    await tester.tap(find.byKey(const Key('qr-create-d2')));
    await tester.pumpAndSettle();

    expect(backend.count('POST', '/api/v1/devices/d2/order-code'), 1);
  });

  testWidgets('disable_asks_first_then_deletes_the_code', (tester) async {
    await openQr(tester, codes: [codeJson('d1', 'abc')]);
    backend.on('DELETE', '/api/v1/devices/d1/order-code', (_) => FakeResponse(204));

    await tester.tap(find.byKey(const Key('qr-disable-d1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('qr-disable-confirm')), findsOneWidget);
    expect(backend.count('DELETE', '/api/v1/devices/d1/order-code'), 0);

    await tester.tap(find.text(ar.back)); // declined
    await tester.pumpAndSettle();
    expect(backend.count('DELETE', '/api/v1/devices/d1/order-code'), 0);

    await tester.tap(find.byKey(const Key('qr-disable-d1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('qr-disable-confirm')));
    await tester.pumpAndSettle();
    expect(backend.count('DELETE', '/api/v1/devices/d1/order-code'), 1);
  });

  testWidgets('pause_switch_calls_api', (tester) async {
    await openQr(tester);
    backend.on('PUT', pausePath, (_) => FakeResponse(204));

    await tester.tap(find.byKey(const Key('qr-paused-switch')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('PUT', pausePath), {'paused': true});
  });

  testWidgets('pause_switch_shows_the_branch_state', (tester) async {
    await openQr(tester, paused: true);

    expect(tester.widget<Switch>(find.descendant(of: find.byKey(const Key('qr-paused-switch')), matching: find.byType(Switch))).value, isTrue);
  });

  testWidgets('print_sheet_hands_a_pdf_with_only_the_devices_that_have_codes_to_the_printer', (tester) async {
    Uint8List? printed;
    await openQr(tester, codes: [codeJson('d1', 'abc')], overrides: [
      qrSheetPrinterProvider.overrideWithValue((bytes) async => printed = bytes),
    ]);

    await tester.tap(find.byKey(const Key('qr-print')));
    await tester.runAsync(() => Future<void>.delayed(const Duration(seconds: 1)));
    await tester.pumpAndSettle();

    expect(printed, isNotNull);
    expect(latin1.decode(printed!.sublist(0, 5)), '%PDF-');
  });

  testWidgets('print_is_disabled_without_any_code', (tester) async {
    await openQr(tester);

    expect(tester.widget<ButtonStyleButton>(find.byKey(const Key('qr-print'))).onPressed, isNull);
  });

  group('pdf', () {
    int pages(Uint8List pdf) => RegExp(r'/Type\s*/Page(?![s\w])').allMatches(latin1.decode(pdf)).length;

    List<OrderCodeDto> codes(int n) => [for (var i = 0; i < n; i++) OrderCodeDto(deviceId: 'd$i', deviceName: 'PS $i', code: 'c$i', url: 'https://x.test/o/c$i')];

    testWidgets('pdf_has_one_label_per_code', (tester) async {
      final bytes = await tester.runAsync(() async {
        TestWidgetsFlutterBinding.ensureInitialized();
        return (
          one: await buildQrSheetPdf(codes(1), shopName: 'Shop', t: ar),
          six: await buildQrSheetPdf(codes(6), shopName: 'Shop', t: ar),
          seven: await buildQrSheetPdf(codes(7), shopName: 'Shop', t: ar),
          arabic: await buildQrSheetPdf([const OrderCodeDto(deviceId: 'x', deviceName: 'بلايستيشن ١', code: 'c', url: 'https://x.test/o/c')], shopName: 'جيم', t: ar),
        );
      });
      expect(latin1.decode(bytes!.one.sublist(0, 5)), '%PDF-');
      expect(pages(bytes.one), 1);
      expect(pages(bytes.six), 1); // 2 x 3 labels fit one A4 page
      expect(pages(bytes.seven), 2);
      expect(pages(bytes.arabic), 1);
      expect(labelsPerPage, 6);
    });

    test('each_label_carries_its_own_device_and_url', () {
      final pages = qrLabelPages(codes(7));

      expect(pages.map((p) => p.length), [6, 1]);
      final labels = pages.expand((p) => p).toList();
      final input = codes(7);
      expect(labels.length, input.length);
      for (var i = 0; i < input.length; i++) {
        expect(labels[i], (deviceName: input[i].deviceName, url: input[i].url));
      }
      expect(labels.map((l) => l.url).toSet().length, 7);
      expect(labels.map((l) => l.deviceName).toSet().length, 7);
    });

    test('the_font_is_in_the_bundle', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      expect((await rootBundle.load('packages/gl_ui/fonts/IBMPlexSansArabic-Regular.ttf')).lengthInBytes, greaterThan(1000));
    });
  });
}

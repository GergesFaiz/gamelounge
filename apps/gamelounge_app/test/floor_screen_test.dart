import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'support/fake_backend.dart';
import 'support/fake_realtime.dart';
import 'support/floor_harness.dart';

final guidRe = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');

void main() {
  itemTests();

  testWidgets('tapping_available_device_opens_start_sheet', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('start-session-sheet')), findsOneWidget);
  });

  testWidgets('start_posts_session_with_generated_guid_and_same_guid_on_retry', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);
    var calls = 0;
    backend.on('POST', '/api/v1/devices/d1/sessions', (r) {
      calls++;
      if (calls == 1) throw DioException.connectionError(requestOptions: r, reason: 'offline');
      return FakeResponse(201, {
        'id': (r.data as Json)['sessionId'], 'deviceId': 'd1', 'branchId': FakeBackend.branchId, 'status': 'Running', 'mode': 'Single',
        'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
      });
    });

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start-session-submit')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('start-session-error')), findsOneWidget);

    await tester.tap(find.byKey(const Key('start-session-submit')));
    await tester.pumpAndSettle();

    final ids = backend.requests.where((r) => r.path == '/api/v1/devices/d1/sessions').map((r) => (r.data as Json)['sessionId']).toList();
    expect(ids, hasLength(2));
    expect(ids.first, matches(guidRe));
    expect(ids.last, ids.first);
    expect(find.byKey(const Key('start-session-sheet')), findsNothing);
  });

  testWidgets('double_tap_on_start_sends_one_request', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);
    final gate = Completer<void>();
    backend.on('POST', '/api/v1/devices/d1/sessions', (r) async {
      await gate.future;
      return FakeResponse(201, {
        'id': (r.data as Json)['sessionId'], 'deviceId': 'd1', 'branchId': FakeBackend.branchId, 'status': 'Running', 'mode': 'Single',
        'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
      });
    });

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('start-session-submit')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('start-session-submit')), warnIfMissed: false);
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();

    expect(backend.count('POST', '/api/v1/devices/d1/sessions'), 1);
  });

  testWidgets('running_card_shows_ticking_timer', (tester) async {
    await pumpFloor(tester, [deviceJson('d1', status: 'Running', startedAt: serverNow)]);
    expect(find.descendant(of: card('d1'), matching: find.text(formatElapsed(Duration.zero, 'ar'))), findsOneWidget);

    mono += const Duration(seconds: 61);
    await tester.pump(const Duration(seconds: 1));

    expect(find.descendant(of: card('d1'), matching: find.text('٠٠:٠١:٠١')), findsOneWidget);
  });

  testWidgets('move_sheet_lists_only_available_devices', (tester) async {
    await pumpFloor(tester, [
      deviceJson('d1', status: 'Running', startedAt: serverNow),
      deviceJson('d2'),
      deviceJson('d3', status: 'Running', startedAt: serverNow),
      deviceJson('d4', status: 'Disabled'),
      deviceJson('d5'),
    ]);

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-move')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('move-target-d2')), findsOneWidget);
    expect(find.byKey(const Key('move-target-d5')), findsOneWidget);
    expect(find.byKey(const Key('move-target-d1')), findsNothing);
    expect(find.byKey(const Key('move-target-d3')), findsNothing);
    expect(find.byKey(const Key('move-target-d4')), findsNothing);
  });

  testWidgets('move_posts_target_device', (tester) async {
    await pumpFloor(tester, [deviceJson('d1', status: 'Running', startedAt: serverNow), deviceJson('d2')]);
    backend.on('POST', '/api/v1/sessions/s-d1/move', (_) => FakeResponse(200, {
          'id': 's-d1', 'deviceId': 'd2', 'branchId': FakeBackend.branchId, 'status': 'Running', 'mode': 'Single',
          'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
        }));

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-move')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('move-target-d2')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', '/api/v1/sessions/s-d1/move'), {'deviceId': 'd2'});
  });

  testWidgets('pause_on_running_session_posts_pause', (tester) async {
    await pumpFloor(tester, [deviceJson('d1', status: 'Running', startedAt: serverNow)]);
    backend.on('POST', '/api/v1/sessions/s-d1/pause', (_) => FakeResponse(200, {
          'id': 's-d1', 'deviceId': 'd1', 'branchId': FakeBackend.branchId, 'status': 'Paused', 'mode': 'Single',
          'controllers': 2, 'startedAtUtc': serverNow.toIso8601String(), 'segments': <Object>[],
        }));

    await tester.tap(card('d1'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('action-pause')));
    await tester.pumpAndSettle();

    expect(backend.count('POST', '/api/v1/sessions/s-d1/pause'), 1);
  });

  testWidgets('reconnecting_banner_visible_when_connection_down', (tester) async {
    await pumpFloor(tester, [deviceJson('d1')]);
    rt.set(ConnectionStatus.connected);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reconnecting-banner')), findsNothing);

    rt.set(ConnectionStatus.reconnecting);
    await tester.pump();

    expect(find.byKey(const Key('reconnecting-banner')), findsOneWidget);
  });
}

const _itemsPath = '/api/v1/sessions/s-d1/items';

Future<void> _openItems(WidgetTester tester, {required List<Json> Function(Json body) answer}) async {
  await pumpFloor(tester, [deviceJson('d1', status: 'Running', startedAt: serverNow)], routes: (b) => b
    ..on('GET', '/api/v1/products', (_) => FakeResponse(200, [
          {'id': 'p1', 'name': 'Pepsi', 'price': 15, 'category': null, 'isActive': true},
        ]))
    ..on('POST', _itemsPath, (r) => FakeResponse(200, answer(r.data as Json))));
  await tester.tap(card('d1'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('action-items')));
  await tester.pumpAndSettle();
}

Json _pepsi(int quantity) => {'productId': 'p1', 'name': 'Pepsi', 'unitPrice': 15, 'quantity': quantity};

void itemTests() {
  testWidgets('adding_an_item_shows_its_count', (tester) async {
    await _openItems(tester, answer: (_) => [_pepsi(1)]);

    await tester.tap(find.byKey(const Key('product-p1')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', _itemsPath), {'productId': 'p1', 'quantity': 1});
    expect(find.descendant(of: find.byKey(const Key('product-p1')), matching: find.text('×١')), findsOneWidget);
  });

  testWidgets('a_mistaken_item_can_be_removed', (tester) async {
    await _openItems(tester, answer: (b) => b['quantity'] == 1 ? [_pepsi(1)] : []);
    await tester.tap(find.byKey(const Key('product-p1')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('product-remove-p1')));
    await tester.pumpAndSettle();

    expect(backend.lastBody('POST', _itemsPath), {'productId': 'p1', 'quantity': -1});
    expect(find.text('×١'), findsNothing);
    expect(find.byKey(const Key('session-action-notice')), findsOneWidget);
  });
}

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

import 'fake_adapter.dart';

const me = {'userId': 'u1', 'shopId': 's1', 'name': 'Owner', 'role': 'Owner'};

void main() {
  late FakeAdapter adapter;
  late MemoryTokenStore tokens;
  late GlApi api;

  GlApi build() {
    final dio = Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = adapter;
    return GlApi(dio: dio, tokens: tokens);
  }

  setUp(() {
    tokens = MemoryTokenStore();
    adapter = FakeAdapter((r) => FakeResponse(404));
    api = build();
  });

  test('login_stores_tokens_and_normalizes_arabic_digits', () async {
    adapter.handler = (r) => FakeResponse(200, tokensJson('a1', 'r1'));

    final t = await api.login('٠١٠١٢٣٤٥٦٧٨', 'Passw0rd!');

    expect(t.accessToken, 'a1');
    expect((await tokens.read())!.refreshToken, 'r1');
    final sent = adapter.requests.single;
    expect(sent.path, '/api/v1/auth/login');
    expect((sent.data as Map)['phone'], '01012345678');
    expect(sent.headers['Authorization'], isNull);
  });

  test('requests_carry_the_bearer_token', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(200, me);

    final m = await api.me();

    expect(m.role, Role.owner);
    expect(adapter.requests.single.headers['Authorization'], 'Bearer a1');
  });

  test('expired_access_token_refreshes_once_and_retries', () async {
    await tokens.write(const AuthTokens(accessToken: 'old', refreshToken: 'r1'));
    adapter.handler = (r) {
      if (r.path == '/api/v1/auth/refresh') return FakeResponse(200, tokensJson('new', 'r2'));
      return r.headers['Authorization'] == 'Bearer new' ? FakeResponse(200, me) : FakeResponse(401);
    };

    final m = await api.me();

    expect(m.name, 'Owner');
    expect(adapter.count('POST', '/api/v1/auth/refresh'), 1);
    expect((adapter.requests.firstWhere((r) => r.path == '/api/v1/auth/refresh').data as Map)['refreshToken'], 'r1');
    expect((await tokens.read())!.accessToken, 'new');
    expect(adapter.count('GET', '/api/v1/me'), 2);
  });

  test('concurrent_401s_trigger_only_one_refresh', () async {
    await tokens.write(const AuthTokens(accessToken: 'old', refreshToken: 'r1'));
    adapter.handler = (r) async {
      if (r.path == '/api/v1/auth/refresh') {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        return FakeResponse(200, tokensJson('new', 'r2'));
      }
      return r.headers['Authorization'] == 'Bearer new' ? FakeResponse(200, me) : FakeResponse(401);
    };

    final results = await Future.wait([api.me(), api.me(), api.me()]);

    expect(results, hasLength(3));
    expect(adapter.count('POST', '/api/v1/auth/refresh'), 1);
  });

  test('failed_refresh_clears_tokens_and_throws_SessionExpired', () async {
    await tokens.write(const AuthTokens(accessToken: 'old', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(401);

    await expectLater(api.me(), throwsA(isA<SessionExpired>()));
    expect(await tokens.read(), isNull);
    expect(adapter.count('POST', '/api/v1/auth/refresh'), 1);
  });

  test('refresh_lost_to_the_network_keeps_the_session', () async {
    await tokens.write(const AuthTokens(accessToken: 'old', refreshToken: 'r1'));
    adapter.handler = (r) => r.path.endsWith('/auth/refresh')
        ? throw DioException.connectionError(requestOptions: r, reason: 'wifi blip')
        : FakeResponse(401);

    await expectLater(api.me(), throwsA(isA<ApiUnreachable>()));
    expect(await tokens.read(), isNotNull, reason: 'a blip is not a rejected refresh token');
  });

  test('refresh_hitting_a_server_error_keeps_the_session', () async {
    await tokens.write(const AuthTokens(accessToken: 'old', refreshToken: 'r1'));
    adapter.handler = (r) => r.path.endsWith('/auth/refresh') ? FakeResponse(503) : FakeResponse(401);

    await expectLater(api.me(), throwsA(isNot(isA<SessionExpired>())));
    expect(await tokens.read(), isNotNull);
  });

  test('wrong_password_on_login_is_ApiError_401_not_SessionExpired', () async {
    adapter.handler = (r) => FakeResponse(401);

    await expectLater(api.login('01012345678', 'bad'),
        throwsA(isA<ApiError>().having((e) => e.status, 'status', 401)));
    expect(adapter.count('POST', '/api/v1/auth/refresh'), 0);
  });

  test('problem_details_maps_to_ApiError_with_status_and_title', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(409, {'title': 'Conflict', 'status': 409, 'detail': 'Open a shift before checking out.'});

    await expectLater(
      api.checkout('s1', discount: Money.zero, payments: const [PaymentLine(PaymentMethod.cash, Money(1000))]),
      throwsA(isA<ApiError>()
          .having((e) => e.status, 'status', 409)
          .having((e) => e.title, 'title', 'Conflict')
          .having((e) => e.detail, 'detail', 'Open a shift before checking out.')),
    );
  });

  test('validation_problem_exposes_field_errors', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(422, {
          'title': 'One or more validation errors occurred.',
          'status': 422,
          'errors': {'payments': ['Paid amount is less than the total.']},
        });

    final e = await api
        .checkout('s1', discount: Money.zero, payments: const [PaymentLine(PaymentMethod.cash, Money(100))])
        .then<ApiError?>((_) => null, onError: (Object e) => e as ApiError);

    expect(e!.errors['payments'], ['Paid amount is less than the total.']);
  });

  test('connection_error_maps_to_ApiUnreachable', () async {
    adapter.handler = (r) => throw DioException.connectionError(requestOptions: r, reason: 'refused');

    await expectLater(api.login('01012345678', 'x'), throwsA(isA<ApiUnreachable>()));
  });

  test('checkout_sends_money_as_egp_numbers', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(200,
        {'sessionId': 's1', 'total': 25.5, 'paid': 30, 'change': 4.5, 'closedAtUtc': '2027-01-15T10:00:00Z'});

    final receipt = await api.checkout('s1',
        discount: const Money(150),
        payments: const [PaymentLine(PaymentMethod.instaPay, Money(500)), PaymentLine(PaymentMethod.cash, Money(2500))]);

    expect(receipt.change, const Money(450));
    final body = adapter.requests.single.data as Map;
    expect(body['discount'], 1.5);
    expect(body['payments'], [
      {'method': 'InstaPay', 'amount': 5},
      {'method': 'Cash', 'amount': 25},
    ]);
  });

  test('create_sale_posts_lines_and_payments', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(201, {
          'id': 'sale1',
          'branchId': 'b1',
          'total': 30,
          'paid': 50,
          'change': 20,
          'createdAtUtc': '2027-01-15T10:00:00Z',
          'lines': [
            {'productId': 'p1', 'name': 'Pepsi', 'unitPrice': 15, 'quantity': 2},
          ],
        });

    final sale = await api.createSale('b1',
        saleId: 'sale1',
        lines: const [(productId: 'p1', quantity: 2)],
        discount: Money.zero,
        payments: const [PaymentLine(PaymentMethod.cash, Money(5000))]);

    expect(sale.total, const Money(3000));
    expect(sale.change, const Money(2000));
    expect(sale.lines.single.name, 'Pepsi');
    final sent = adapter.requests.single;
    expect(sent.method, 'POST');
    expect(sent.path, '/api/v1/branches/b1/sales');
    expect(sent.data, {
      'saleId': 'sale1',
      'lines': [
        {'productId': 'p1', 'quantity': 2},
      ],
      'discount': 0,
      'payments': [
        {'method': 'Cash', 'amount': 50},
      ],
    });
  });

  test('order_code_methods_use_staff_routes', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    const dto = {'deviceId': 'd1', 'deviceName': 'PS5-1', 'code': 'abc', 'url': 'http://x/o/abc'};

    adapter.handler = (r) => FakeResponse(200, dto);
    final code = await api.createOrderCode('d1');
    expect(code.url, 'http://x/o/abc');
    expect(code.deviceName, 'PS5-1');
    expect('${adapter.requests.last.method} ${adapter.requests.last.path}', 'POST /api/v1/devices/d1/order-code');

    adapter.handler = (r) => FakeResponse(204);
    await api.deleteOrderCode('d1');
    expect('${adapter.requests.last.method} ${adapter.requests.last.path}', 'DELETE /api/v1/devices/d1/order-code');

    await api.setQrOrderingPaused('b1', true);
    expect('${adapter.requests.last.method} ${adapter.requests.last.path}', 'PUT /api/v1/branches/b1/qr-ordering');
    expect(adapter.requests.last.data, {'paused': true});

    adapter.handler = (r) => FakeResponse(200, [dto]);
    expect((await api.orderCodes('b1')).single.code, 'abc');
    expect(adapter.requests.last.path, '/api/v1/branches/b1/order-codes');
  });

  const orderJson = {
    'id': 'o1',
    'deviceId': 'd1',
    'deviceName': 'PS5-1',
    'sessionId': 's1',
    'status': 'Pending',
    'note': 'cold please',
    'rejectReason': null,
    'rejectNote': null,
    'total': 10.5,
    'createdAtUtc': '2027-01-15T10:00:00+00:00',
    'decidedAtUtc': null,
    'lines': [
      {'productId': 'p1', 'name': 'Tea', 'unitPrice': 5.25, 'quantity': 2},
    ],
  };

  test('orders_list_defaults_to_pending_and_all_sets_the_query', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(200, [orderJson]);

    final pending = await api.orders('b1');
    expect(adapter.requests.last.path, '/api/v1/branches/b1/orders');
    expect(adapter.requests.last.queryParameters, {'status': 'pending'});
    final o = pending.single;
    expect((o.id, o.deviceName, o.sessionId, o.status, o.note), ('o1', 'PS5-1', 's1', OrderStatus.pending, 'cold please'));
    expect(o.total, const Money(1050));
    expect(o.decidedAtUtc, isNull);
    expect(o.rejectReason, isNull);
    final line = o.lines.single;
    expect((line.productId, line.name, line.unitPrice, line.quantity), ('p1', 'Tea', const Money(525), 2));

    await api.orders('b1', all: true);
    expect(adapter.requests.last.queryParameters, {'status': 'all'});
  });

  test('accept_and_reject_post_to_order_routes', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(200, {...orderJson, 'status': 'Accepted', 'decidedAtUtc': '2027-01-15T10:01:00+00:00'});

    final accepted = await api.acceptOrder('o1');
    expect('${adapter.requests.last.method} ${adapter.requests.last.path}', 'POST /api/v1/orders/o1/accept');
    expect(accepted.status, OrderStatus.accepted);
    expect(accepted.decidedAtUtc, DateTime.utc(2027, 1, 15, 10, 1));

    adapter.handler = (r) => FakeResponse(200, {...orderJson, 'status': 'Rejected', 'rejectReason': 'other', 'rejectNote': 'closing'});
    final rejected = await api.rejectOrder('o1', reason: RejectReason.other, note: 'closing');
    expect('${adapter.requests.last.method} ${adapter.requests.last.path}', 'POST /api/v1/orders/o1/reject');
    expect(adapter.requests.last.data, {'reason': 'other', 'note': 'closing'});
    expect((rejected.status, rejected.rejectReason, rejected.rejectNote), (OrderStatus.rejected, RejectReason.other, 'closing'));

    await api.rejectOrder('o1', reason: RejectReason.outOfStock);
    expect(adapter.requests.last.data, {'reason': 'outOfStock', 'note': null});
  });

  test('reject_reasons_use_the_wire_names', () {
    expect(RejectReason.values.map((r) => r.toJson()), ['outOfStock', 'wrongOrder', 'duplicate', 'other']);
    expect(RejectReason.fromJson('wrongOrder'), RejectReason.wrongOrder);
  });

  test('conflict_code_surfaces_on_ApiError', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(409, {'title': 'Conflict', 'status': 409, 'detail': 'Decide the waiting orders.', 'code': 'pendingOrders'});

    final e = await api
        .checkout('s1', discount: Money.zero, payments: const [PaymentLine(PaymentMethod.cash, Money(1000))])
        .then<ApiError?>((_) => null, onError: (Object e) => e as ApiError);

    expect((e!.status, e.code), (409, 'pendingOrders'));
    expect(const ApiError(500).code, isNull);
  });

  test('floor_and_items_read_the_new_fields_and_default_when_absent', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(200, [
          {'productId': 'p1', 'name': 'Tea', 'unitPrice': 5, 'quantity': 1, 'fromOrder': true},
          {'productId': 'p2', 'name': 'Cola', 'unitPrice': 7, 'quantity': 1},
        ]);
    final items = await api.addItem('s1', productId: 'p1', quantity: 1);
    expect(items.map((i) => i.fromOrder), [true, false]);

    final device = {'deviceId': 'd1', 'name': 'PS5-1', 'kind': 'Ps5', 'status': 'Available', 'session': null};
    adapter.handler = (r) => FakeResponse(200, {'serverNowUtc': '2027-01-15T10:00:00+00:00', 'devices': [{...device, 'pendingOrders': 3}, device]});
    final floor = await api.floor('b1');
    expect(floor.devices.map((d) => d.pendingOrders), [3, 0]);
  });

  test('session_items_gets_the_lines_with_their_origin', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) {
      expect((r.method, r.path), ('GET', '/api/v1/sessions/s1/items'));
      return FakeResponse(200, [
        {'productId': 'p1', 'name': 'Tea', 'unitPrice': 5, 'quantity': 2, 'fromOrder': true},
      ]);
    };

    final items = await api.sessionItems('s1');

    expect(items.single.fromOrder, isTrue);
    expect(items.single.quantity, 2);
  });

  test('branch_reads_qr_ordering_paused', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(200, [
          {'id': 'b1', 'name': 'Main', 'qrOrderingPaused': true},
        ]);

    expect((await api.branches()).single.qrOrderingPaused, isTrue);
  });
  test('till_commands_are_posted_unchanged', () async {
    adapter.handler = (r) => FakeResponse(200, {'results': <Object>[], 'snapshot': <String, Object>{}});
    final command = {'id': 'c1', 'type': 'start', 'atUtc': '2027-01-15T10:00:00.000Z', 'byUserId': 'u1', 'ratePerHour': 40};

    final r = await api.sendTillCommands('b1', [command]);

    expect(r['results'], isEmpty);
    expect(adapter.requests.single.path, '/api/v1/branches/b1/till/commands');
    expect((adapter.requests.single.data as Map)['commands'], [command]);
  });

  test('flags_report_parses_rows', () async {
    adapter.handler = (r) => FakeResponse(200, [
          {'atUtc': '2027-01-15T10:00:00Z', 'type': 'start', 'userName': 'Mona', 'outcome': 'rejected', 'flags': ['rateChanged'], 'detail': 'deviceBusy'},
        ]);

    final rows = await api.flags(from: DateTime(2027, 1, 15), to: DateTime(2027, 1, 15));

    expect(rows.single.atUtc, DateTime.utc(2027, 1, 15, 10));
    expect((rows.single.type, rows.single.userName, rows.single.rejected, rows.single.detail), ('start', 'Mona', true, 'deviceBusy'));
    expect(rows.single.flags, ['rateChanged']);
  });

}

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

  test('branch_reads_qr_ordering_paused', () async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    adapter.handler = (r) => FakeResponse(200, [
          {'id': 'b1', 'name': 'Main', 'qrOrderingPaused': true},
        ]);

    expect((await api.branches()).single.qrOrderingPaused, isTrue);
  });
}

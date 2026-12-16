import 'dart:async';

import 'package:dio/dio.dart';
import 'package:gl_core/gl_core.dart';

import 'errors.dart';
import 'models.dart';
import 'token_store.dart';

const _v1 = '/api/v1';
const _unauthenticated = {'$_v1/auth/login', '$_v1/auth/register-shop', '$_v1/auth/refresh'};

/// Typed client for every route of contracts/openapi.v1.json.
///
/// Errors: [ApiError] for server answers, [SessionExpired] when the refresh token is rejected (tokens are
/// cleared), [ApiUnreachable] when there is no answer.
class GlApi {
  GlApi({required Dio dio, required TokenStore tokens})
      : _dio = dio,
        _tokens = tokens {
    _dio.interceptors.add(_AuthInterceptor(dio, tokens));
  }

  final Dio _dio;
  final TokenStore _tokens;

  /// Contract operation → method name. `contract_test.dart` keeps this equal to the contract.
  static const routes = <String, String>{
    'POST $_v1/auth/register-shop': 'registerShop',
    'POST $_v1/auth/login': 'login',
    'POST $_v1/auth/refresh': 'refresh',
    'POST $_v1/auth/logout': 'logout',
    'GET $_v1/me': 'me',
    'GET $_v1/branches': 'branches',
    'POST $_v1/branches': 'createBranch',
    'GET $_v1/staff': 'staff',
    'POST $_v1/staff': 'createStaff',
    'PATCH $_v1/staff/{id}': 'patchStaff',
    'GET $_v1/branches/{branchId}/devices': 'devices',
    'POST $_v1/branches/{branchId}/devices': 'createDevice',
    'PATCH $_v1/devices/{id}': 'patchDevice',
    'PUT $_v1/devices/{id}/rates': 'setRates',
    'POST $_v1/devices/{id}/order-code': 'createOrderCode',
    'DELETE $_v1/devices/{id}/order-code': 'deleteOrderCode',
    'GET $_v1/branches/{branchId}/order-codes': 'orderCodes',
    'PUT $_v1/branches/{branchId}/qr-ordering': 'setQrOrderingPaused',
    'POST $_v1/devices/{deviceId}/sessions': 'startSession',
    'GET $_v1/sessions/{id}/bill': 'bill',
    'POST $_v1/sessions/{id}/pause': 'pause',
    'POST $_v1/sessions/{id}/resume': 'resume',
    'POST $_v1/sessions/{id}/mode': 'changeMode',
    'POST $_v1/sessions/{id}/move': 'move',
    'POST $_v1/sessions/{id}/checkout': 'checkout',
    'GET $_v1/sessions/{id}/items': 'sessionItems',
    'POST $_v1/sessions/{id}/items': 'addItem',
    'POST $_v1/branches/{branchId}/sales': 'createSale',
    'GET $_v1/products': 'products',
    'POST $_v1/products': 'createProduct',
    'PATCH $_v1/products/{id}': 'patchProduct',
    'POST $_v1/branches/{branchId}/shifts/open': 'openShift',
    'GET $_v1/branches/{branchId}/shifts/current': 'currentShift',
    'POST $_v1/shifts/{id}/drawer-entries': 'addExpense',
    'POST $_v1/shifts/{id}/close': 'closeShift',
    'POST $_v1/staff/{id}/attendance': 'recordAttendance',
    'POST $_v1/staff/{id}/advances': 'giveAdvance',
    'GET $_v1/staff/{id}/payroll': 'payroll',
    'GET $_v1/reports/revenue': 'revenue',
    'GET $_v1/reports/shifts': 'shiftReport',
    'GET $_v1/reports/voids': 'voids',
    'GET $_v1/branches/{branchId}/orders': 'orders',
    'POST $_v1/orders/{id}/accept': 'acceptOrder',
    'POST $_v1/orders/{id}/reject': 'rejectOrder',
    'GET $_v1/branches/{branchId}/floor': 'floor',
    'GET $_v1/branches/{branchId}/till': 'tillSnapshot',
    'POST $_v1/branches/{branchId}/till/commands': 'sendTillCommands',
    'GET $_v1/reports/flags': 'flags',
  };

  // ---- auth -------------------------------------------------------------------------------------

  Future<AuthTokens> registerShop({required String shopName, required String ownerName, required String phone, required String password}) =>
      _store(_send('POST', '$_v1/auth/register-shop', body: {
        'shopName': shopName,
        'ownerName': ownerName,
        'phone': normalizeDigits(phone),
        'password': password,
      }));

  Future<AuthTokens> login(String phone, String password) =>
      _store(_send('POST', '$_v1/auth/login', body: {'phone': normalizeDigits(phone.trim()), 'password': password}));

  Future<AuthTokens> refresh(String refreshToken) =>
      _store(_send('POST', '$_v1/auth/refresh', body: {'refreshToken': refreshToken}));

  /// Revokes the refresh token on the server (best effort) and forgets the tokens locally.
  Future<void> logout() async {
    final t = await _tokens.read();
    try {
      if (t != null) await _send('POST', '$_v1/auth/logout', body: {'refreshToken': t.refreshToken});
    } on Exception {
      // Logging out must work offline too.
    } finally {
      await _tokens.clear();
    }
  }

  Future<Me> me() async => Me.fromJson(await _json('GET', '$_v1/me'));

  // ---- shop setup -------------------------------------------------------------------------------

  Future<List<Branch>> branches() async => _jsonList(await _send('GET', '$_v1/branches'), Branch.fromJson);

  Future<Branch> createBranch(String name) async => Branch.fromJson(await _json('POST', '$_v1/branches', body: {'name': name}));

  // ---- QR ordering ------------------------------------------------------------------------------
  // The public page routes (/api/public/v1) are called by the customer page, not by the app.

  /// Issues a new code for the device; the previous one stops working.
  Future<OrderCodeDto> createOrderCode(String deviceId) async => OrderCodeDto.fromJson(await _json('POST', '$_v1/devices/$deviceId/order-code'));

  Future<void> deleteOrderCode(String deviceId) async {
    await _send('DELETE', '$_v1/devices/$deviceId/order-code');
  }

  Future<List<OrderCodeDto>> orderCodes(String branchId) async =>
      _jsonList(await _send('GET', '$_v1/branches/$branchId/order-codes'), OrderCodeDto.fromJson);

  Future<void> setQrOrderingPaused(String branchId, bool paused) async {
    await _send('PUT', '$_v1/branches/$branchId/qr-ordering', body: {'paused': paused});
  }

  /// The branch's orders, oldest first: those waiting for a decision, or with [all] every order of the last 24 hours.
  Future<List<OrderDto>> orders(String branchId, {bool all = false}) async => _jsonList(
      await _send('GET', '$_v1/branches/$branchId/orders', query: {'status': all ? 'all' : 'pending'}), OrderDto.fromJson);

  /// Puts the order's lines on the session's bill. 409 codes: `notPending`, `noSession`.
  Future<OrderDto> acceptOrder(String id) async => OrderDto.fromJson(await _json('POST', '$_v1/orders/$id/accept'));

  /// [note] is required for [RejectReason.other].
  Future<OrderDto> rejectOrder(String id, {required RejectReason reason, String? note}) async =>
      OrderDto.fromJson(await _json('POST', '$_v1/orders/$id/reject', body: {'reason': reason.toJson(), 'note': note}));

  Future<List<Staff>> staff() async => _jsonList(await _send('GET', '$_v1/staff'), Staff.fromJson);

  Future<Staff> createStaff({required String name, required String phone, required String password, required Role role, required Money monthlySalary}) async =>
      Staff.fromJson(await _json('POST', '$_v1/staff', body: {
        'name': name,
        'phone': normalizeDigits(phone),
        'password': password,
        'role': role.toJson(),
        'monthlySalary': monthlySalary.toJson(),
      }));

  Future<Staff> patchStaff(String id, {String? name, Role? role, Money? monthlySalary, bool? isActive}) async =>
      Staff.fromJson(await _json('PATCH', '$_v1/staff/$id', body: {
        'name': ?name,
        'role': ?role?.toJson(),
        'monthlySalary': ?monthlySalary?.toJson(),
        'isActive': ?isActive,
      }));

  Future<List<Device>> devices(String branchId) async => _jsonList(await _send('GET', '$_v1/branches/$branchId/devices'), Device.fromJson);

  Future<Device> createDevice(String branchId, {required String name, required DeviceKind kind}) async =>
      Device.fromJson(await _json('POST', '$_v1/branches/$branchId/devices', body: {'name': name, 'kind': kind.toJson()}));

  Future<Device> patchDevice(String id, {String? name, bool? isActive}) async =>
      Device.fromJson(await _json('PATCH', '$_v1/devices/$id', body: {'name': ?name, 'isActive': ?isActive}));

  Future<Device> setRates(String id, {required Money single, required Money multi}) async =>
      Device.fromJson(await _json('PUT', '$_v1/devices/$id/rates', body: {'single': single.toJson(), 'multi': multi.toJson()}));

  // ---- sessions ---------------------------------------------------------------------------------

  /// Idempotent on [sessionId]: retrying with the same id returns the same session.
  Future<SessionDto> startSession({required String deviceId, required String sessionId, required DeviceMode mode, required int controllers}) async =>
      SessionDto.fromJson(await _json('POST', '$_v1/devices/$deviceId/sessions',
          body: {'sessionId': sessionId, 'mode': mode.toJson(), 'controllers': controllers}));

  Future<BillDto> bill(String sessionId) async => BillDto.fromJson(await _json('GET', '$_v1/sessions/$sessionId/bill'));

  Future<SessionDto> pause(String sessionId) async => SessionDto.fromJson(await _json('POST', '$_v1/sessions/$sessionId/pause'));

  Future<SessionDto> resume(String sessionId) async => SessionDto.fromJson(await _json('POST', '$_v1/sessions/$sessionId/resume'));

  Future<SessionDto> changeMode(String sessionId, DeviceMode mode) async =>
      SessionDto.fromJson(await _json('POST', '$_v1/sessions/$sessionId/mode', body: {'mode': mode.toJson()}));

  Future<SessionDto> move(String sessionId, String deviceId) async =>
      SessionDto.fromJson(await _json('POST', '$_v1/sessions/$sessionId/move', body: {'deviceId': deviceId}));

  Future<ReceiptDto> checkout(String sessionId, {required Money discount, required List<PaymentLine> payments}) async =>
      ReceiptDto.fromJson(await _json('POST', '$_v1/sessions/$sessionId/checkout', body: {
        'discount': discount.toJson(),
        'payments': [for (final p in payments) p.toJson()],
      }));

  /// The session's lines; a line from an accepted QR order has `fromOrder` set.
  Future<List<SessionItem>> sessionItems(String sessionId) async => _jsonList(await _send('GET', '$_v1/sessions/$sessionId/items'), SessionItem.fromJson);

  /// Positive [quantity] adds, negative removes. Returns the session's items.
  Future<List<SessionItem>> addItem(String sessionId, {required String productId, required int quantity}) async => _jsonList(
      await _send('POST', '$_v1/sessions/$sessionId/items', body: {'productId': productId, 'quantity': quantity}), SessionItem.fromJson);

  /// Counter sale. Repeating [saleId] returns the stored sale.
  Future<SaleDto> createSale(String branchId,
          {required String saleId,
          required List<({String productId, int quantity})> lines,
          required Money discount,
          required List<PaymentLine> payments}) async =>
      SaleDto.fromJson(await _json('POST', '$_v1/branches/$branchId/sales', body: {
        'saleId': saleId,
        'lines': [for (final l in lines) {'productId': l.productId, 'quantity': l.quantity}],
        'discount': discount.toJson(),
        'payments': [for (final p in payments) p.toJson()],
      }));

  // ---- products ---------------------------------------------------------------------------------

  Future<List<Product>> products() async => _jsonList(await _send('GET', '$_v1/products'), Product.fromJson);

  Future<Product> createProduct({required String name, required Money price, String? category}) async =>
      Product.fromJson(await _json('POST', '$_v1/products', body: {'name': name, 'price': price.toJson(), 'category': category}));

  Future<Product> patchProduct(String id, {String? name, Money? price, String? category, bool? isActive}) async =>
      Product.fromJson(await _json('PATCH', '$_v1/products/$id', body: {
        'name': ?name,
        'price': ?price?.toJson(),
        'category': ?category,
        'isActive': ?isActive,
      }));

  // ---- shifts -----------------------------------------------------------------------------------

  Future<ShiftDto> openShift(String branchId, Money openingCash) async =>
      ShiftDto.fromJson(await _json('POST', '$_v1/branches/$branchId/shifts/open', body: {'openingCash': openingCash.toJson()}));

  /// Null when the branch has no open shift (204).
  Future<ShiftDto?> currentShift(String branchId) async {
    final data = await _send('GET', '$_v1/branches/$branchId/shifts/current');
    return data is Map ? ShiftDto.fromJson(data.cast<String, dynamic>()) : null;
  }

  Future<ShiftDto> addExpense(String shiftId, {required Money amount, required String note}) async =>
      ShiftDto.fromJson(await _json('POST', '$_v1/shifts/$shiftId/drawer-entries',
          body: {'kind': 'Expense', 'amount': amount.toJson(), 'note': note}));

  Future<ShiftSummaryDto> closeShift(String shiftId, Money countedCash) async =>
      ShiftSummaryDto.fromJson(await _json('POST', '$_v1/shifts/$shiftId/close', body: {'countedCash': countedCash.toJson()}));

  // ---- staff money ------------------------------------------------------------------------------

  Future<Attendance> recordAttendance(String staffId, {required DateTime date, required AttendanceStatus status, String? checkIn, String? checkOut}) async =>
      Attendance.fromJson(await _json('POST', '$_v1/staff/$staffId/attendance', body: {
        'date': formatApiDate(date),
        'status': status.toJson(),
        'checkIn': ?checkIn,
        'checkOut': ?checkOut,
      }));

  /// When [payFromDrawer], [branchId] names the branch whose open shift pays it.
  Future<Advance> giveAdvance(String staffId, {required Money amount, String? note, required bool payFromDrawer, String? branchId}) async =>
      Advance.fromJson(await _json('POST', '$_v1/staff/$staffId/advances', body: {
        'amount': amount.toJson(),
        'note': note,
        'payFromDrawer': payFromDrawer,
        'branchId': ?branchId,
      }));

  Future<Payroll> payroll(String staffId, {required int year, required int month}) async => Payroll.fromJson(await _json(
      'GET', '$_v1/staff/$staffId/payroll',
      query: {'month': '${year.toString().padLeft(4, '0')}-${month.toString().padLeft(2, '0')}'}));

  // ---- reports and floor ------------------------------------------------------------------------

  /// [from] and [to] are shop-local calendar dates, both inclusive.
  Future<RevenueReport> revenue({required DateTime from, required DateTime to, required RevenueGroupBy groupBy}) async =>
      RevenueReport.fromJson(await _json('GET', '$_v1/reports/revenue',
          query: {'from': formatApiDate(from), 'to': formatApiDate(to), 'groupBy': groupBy.name}));

  Future<List<ShiftSummaryDto>> shiftReport({required DateTime from, required DateTime to}) async => _jsonList(
      await _send('GET', '$_v1/reports/shifts', query: {'from': formatApiDate(from), 'to': formatApiDate(to)}),
      ShiftSummaryDto.fromJson);

  /// Removed bill items and rejected orders; [from] and [to] are shop-local calendar dates, both inclusive.
  Future<VoidsReport> voids({required DateTime from, required DateTime to}) async => VoidsReport.fromJson(
      await _json('GET', '$_v1/reports/voids', query: {'from': formatApiDate(from), 'to': formatApiDate(to)}));

  Future<FloorDto> floor(String branchId) async => FloorDto.fromJson(await _json('GET', '$_v1/branches/$branchId/floor'));

  // ---- offline till -----------------------------------------------------------------------------
  // Raw JSON on purpose: the till stores exactly what the wire carries and edits it while offline.

  /// Everything a till needs to work offline. [heartbeat] keeps customer ordering open for the branch.
  Future<Json> tillSnapshot(String branchId, {required bool heartbeat}) =>
      _json('GET', '$_v1/branches/$branchId/till', query: {'heartbeat': '$heartbeat'});

  /// Applies queued commands in order, once each. Answers `{results, snapshot}`.
  Future<Json> sendTillCommands(String branchId, List<Json> commands) =>
      _json('POST', '$_v1/branches/$branchId/till/commands', body: {'commands': commands});

  /// Till actions worth a look: flagged, or refused when replayed.
  Future<List<FlagRow>> flags({required DateTime from, required DateTime to}) async => _jsonList(
      await _send('GET', '$_v1/reports/flags', query: {'from': formatApiDate(from), 'to': formatApiDate(to)}), FlagRow.fromJson);

  // ---- plumbing ---------------------------------------------------------------------------------

  Future<AuthTokens> _store(Future<Object?> request) async {
    final t = AuthTokens.fromJson(_asMap(await request));
    await _tokens.write(t);
    return t;
  }

  Future<Json> _json(String method, String path, {Object? body, Map<String, String>? query}) async =>
      _asMap(await _send(method, path, body: body, query: query));

  static Json _asMap(Object? data) => data is Map ? data.cast<String, dynamic>() : throw const FormatException('Expected a JSON object');

  static List<T> _jsonList<T>(Object? data, T Function(Json) f) =>
      (data as List<dynamic>).map((e) => f((e as Map).cast<String, dynamic>())).toList();

  Future<Object?> _send(String method, String path, {Object? body, Map<String, String>? query}) async {
    try {
      final res = await _dio.request<Object?>(path, data: body, queryParameters: query, options: Options(method: method));
      return res.data;
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  static Exception _map(DioException e) {
    if (e.error is SessionExpired) return e.error! as SessionExpired;
    final res = e.response;
    if (res != null) return ApiError.fromBody(res.statusCode ?? 0, res.data);
    return ApiUnreachable(e.error ?? e.type);
  }
}

/// Adds the bearer token; on 401 refreshes once (shared by concurrent requests) and retries once.
class _AuthInterceptor extends Interceptor {
  _AuthInterceptor(Dio dio, this._tokens)
      : _dio = dio,
        _bare = Dio(dio.options);

  final Dio _dio;
  final Dio _bare;
  final TokenStore _tokens;
  Future<AuthTokens?>? _inflight;

  static const _sentToken = 'gl.sentToken';
  static const _retried = 'gl.retried';

  @override
  Future<void> onRequest(RequestOptions options, RequestInterceptorHandler handler) async {
    if (!_unauthenticated.contains(options.path)) {
      final t = await _tokens.read();
      if (t != null) {
        options.headers['Authorization'] = 'Bearer ${t.accessToken}';
        options.extra[_sentToken] = t.accessToken;
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final req = err.requestOptions;
    if (err.response?.statusCode != 401 || _unauthenticated.contains(req.path) || req.extra[_retried] == true) {
      return handler.next(err);
    }

    final current = await _tokens.read();
    final AuthTokens? fresh;
    try {
      // Another request may already have refreshed while this one was in flight.
      fresh = current != null && current.accessToken != req.extra[_sentToken] ? current : await _refreshOnce();
    } on DioException catch (e) {
      // The refresh never got a verdict (offline, timeout, 5xx): keep the session, report the failure.
      return handler.reject(e);
    }
    if (fresh == null) {
      await _tokens.clear();
      return handler.reject(DioException(requestOptions: req, error: const SessionExpired(), response: err.response));
    }

    req.extra[_retried] = true;
    req.headers['Authorization'] = 'Bearer ${fresh.accessToken}';
    req.extra[_sentToken] = fresh.accessToken;
    try {
      handler.resolve(await _dio.fetch<Object?>(req));
    } on DioException catch (e) {
      handler.reject(e);
    }
  }

  Future<AuthTokens?> _refreshOnce() => _inflight ??= _refresh().whenComplete(() => _inflight = null);

  Future<AuthTokens?> _refresh() async {
    final t = await _tokens.read();
    if (t == null) return null;
    try {
      _bare.httpClientAdapter = _dio.httpClientAdapter;
      final res = await _bare.post<Object?>('$_v1/auth/refresh', data: {'refreshToken': t.refreshToken});
      final fresh = AuthTokens.fromJson((res.data! as Map).cast<String, dynamic>());
      await _tokens.write(fresh);
      return fresh;
    } on DioException catch (e) {
      // Only the server saying no ends the session; a network or server failure is rethrown.
      if (const {400, 401, 403}.contains(e.response?.statusCode)) return null;
      rethrow;
    }
  }
}

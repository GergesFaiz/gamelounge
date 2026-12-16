import 'package:dio/dio.dart';
import 'package:gamelounge_app/offline/local_store.dart';
import 'package:gamelounge_app/offline/till_api.dart';
import 'package:gamelounge_app/offline/till_projection.dart';
import 'package:gl_api/gl_api.dart';

import 'fake_backend.dart';

final noon = DateTime.utc(2027, 1, 15, 12);

const tea = <String, dynamic>{'id': 'tea', 'name': 'Tea', 'price': 5, 'category': null, 'isActive': true};

Json idleDevice(String id, {bool disabled = false}) => <String, dynamic>{
  'deviceId': id,
  'name': 'PS $id',
  'kind': 'Ps5',
  'status': disabled ? 'Disabled' : 'Available',
  'session': null,
  'pendingOrders': 0,
};

Json busyDevice(String id, String sessionId, {int pendingOrders = 0}) => <String, dynamic>{
  ...idleDevice(id),
  'status': 'Running',
  'pendingOrders': pendingOrders,
  'session': {
    'sessionId': sessionId,
    'status': 'Running',
    'mode': 'single',
    'controllers': 2,
    'segments': [
      {'deviceId': id, 'mode': 'single', 'ratePerHour': 40, 'startedAtUtc': noon.toIso8601String(), 'endedAtUtc': null},
    ],
  },
};

/// A branch as the server would describe it: two idle devices at 40/60, Tea at 5, a shift with 100 in the drawer.
Json tillSnapshot({bool shift = true, List<Json> orders = const [], List<Json>? devices}) => <String, dynamic>{
  'serverNowUtc': noon.toIso8601String(),
  'devices': devices ?? [idleDevice('d1'), idleDevice('d2')],
  'rates': [
    {'deviceId': 'd1', 'single': 40, 'multi': 60},
    {'deviceId': 'd2', 'single': 40, 'multi': 60},
  ],
  'products': [tea],
  'shift': shift
      ? {
          'id': 'shift-1',
          'branchId': FakeBackend.branchId,
          'openedByUserId': 'u1',
          'openedAtUtc': noon.toIso8601String(),
          'openingCash': 100,
          'expectedCash': 100,
          'closedAtUtc': null,
        }
      : null,
  'payments': <String, dynamic>{},
  'sessions': <dynamic>[],
  'orders': orders,
};

Json pendingOrder(String id, String sessionId, {String deviceId = 'd1'}) => <String, dynamic>{
  'id': id,
  'deviceId': deviceId,
  'deviceName': 'PS $deviceId',
  'sessionId': sessionId,
  'status': 'Pending',
  'note': null,
  'rejectReason': null,
  'rejectNote': null,
  'total': 10,
  'createdAtUtc': noon.toIso8601String(),
  'decidedAtUtc': null,
  'lines': [
    {'productId': 'tea', 'name': 'Tea', 'unitPrice': 5, 'quantity': 2},
  ],
};

/// The till routes over [FakeBackend], with a cable that can be pulled.
class FakeTill {
  FakeTill({Role role = Role.cashier, Json? snapshot}) : snapshot = snapshot ?? tillSnapshot() {
    backend.signInAs(role);
    for (final path in ['/api/v1/me', '/api/v1/branches']) {
      final answer = backend.handlerFor('GET', path)!;
      backend.on('GET', path, (r) => down ? _cut(r) : answer(r));
    }
    backend.on('GET', '/api/v1/branches/${FakeBackend.branchId}/till', (r) {
      if (down) return _cut(r);
      heartbeats.add(r.queryParameters['heartbeat'] == 'true');
      return FakeResponse(200, this.snapshot);
    });
    backend.on('POST', '/api/v1/branches/${FakeBackend.branchId}/till/commands', (r) {
      if (down) return _cut(r);
      final commands = [for (final c in (r.data as Json)['commands'] as List<dynamic>) c as Json];
      received.addAll(commands);
      if (failWith != null && commands.any((c) => poison.isEmpty || poison.contains(c['type']))) {
        return FakeResponse(failWith!, {'title': 'no', 'status': failWith});
      }
      if (loseAnswer) {
        loseAnswer = false;
        down = true;
        return _cut(r);
      }
      // The server's own state moves with what it applies.
      for (final c in commands) {
        if (refuse[c['type']] == null) this.snapshot = applyCommand(this.snapshot, c);
      }
      return FakeResponse(200, {
        'results': [
          for (final c in commands)
            {'id': c['id'], 'outcome': refuse[c['type']] == null ? 'applied' : 'rejected', 'code': refuse[c['type']], 'detail': null},
        ],
        'snapshot': this.snapshot,
      });
    });
  }

  final backend = FakeBackend();
  final store = MemoryLocalStore();
  final tokens = MemoryTokenStore();
  final received = <Json>[];
  final heartbeats = <bool>[];
  final refuse = <String, String>{};

  /// A batch with one of these types (any batch when empty) gets [failWith] as a whole.
  int? failWith;
  final poison = <String>{};
  Json snapshot;
  var down = false;
  var loseAnswer = false;
  var monotonic = Duration.zero;
  var deviceNow = noon;

  static FakeResponse _cut(RequestOptions r) => throw DioException.connectionError(requestOptions: r, reason: 'cable pulled');

  /// A till app: a new one on the same [store] is the app restarted.
  Future<TillApi> open() async {
    await tokens.write(const AuthTokens(accessToken: 'a1', refreshToken: 'r1'));
    final dio = Dio(BaseOptions(baseUrl: 'http://api.test', contentType: Headers.jsonContentType))..httpClientAdapter = backend;
    return TillApi(dio: dio, tokens: tokens, store: store, deviceNow: () => deviceNow, monotonic: () => monotonic);
  }

  /// Signed in with the branch loaded, as after the first screen.
  Future<TillApi> ready() async {
    final api = await open();
    await api.me();
    await api.branches();
    await api.floor(FakeBackend.branchId);
    return api;
  }

  void advance(Duration d) {
    monotonic += d;
    deviceNow = deviceNow.add(d);
  }

  Future<Json> stored() async => (await store.read())!;
}

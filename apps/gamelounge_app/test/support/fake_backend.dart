import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:gamelounge_app/app/app.dart';
import 'package:gamelounge_app/app/providers.dart';
import 'package:gl_api/gl_api.dart';


class FakeResponse {
  FakeResponse(this.status, [this.body]);
  final int status;
  final Object? body;
}

typedef Handler = FutureOr<FakeResponse> Function(RequestOptions r);

/// An in-memory API: tests register answers per "METHOD /path"; anything unregistered is a 404 problem.
class FakeBackend implements HttpClientAdapter {
  final _routes = <String, Handler>{};
  final requests = <RequestOptions>[];

  void on(String method, String path, Handler h) => _routes['$method $path'] = h;

  Handler? handlerFor(String method, String path) => _routes['$method $path'];

  int count(String method, String path) => requests.where((r) => r.method == method && r.path == path).length;

  Json? lastBody(String method, String path) {
    final r = requests.lastWhere((r) => r.method == method && r.path == path);
    return r.data is String ? jsonDecode(r.data as String) as Json : r.data as Json?;
  }

  static const shopId = 'shop-1';
  static const branchId = 'branch-1';

  /// Login (any password but "wrong"), /me and /branches answer as a user of [role].
  void signInAs(Role role) {
    on('POST', '/api/v1/auth/login', (r) {
      final body = r.data as Json;
      return body['password'] == 'wrong'
          ? FakeResponse(401, {'title': 'Invalid credentials', 'status': 401})
          : FakeResponse(200, {'accessToken': 'a1', 'refreshToken': 'r1', 'expiresInSeconds': 900});
    });
    on('POST', '/api/v1/auth/logout', (_) => FakeResponse(204));
    on('GET', '/api/v1/me', (_) => FakeResponse(200, {'userId': 'u1', 'shopId': shopId, 'name': 'Mona', 'role': role.toJson()}));
    on('GET', '/api/v1/branches', (_) => FakeResponse(200, [
          {'id': branchId, 'name': 'Main'},
        ]));
  }

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final h = _routes['${options.method} ${options.path}'];
    final res = h == null ? FakeResponse(404, {'title': 'Not Found', 'status': 404}) : await h(options);
    return ResponseBody.fromString(
      res.body == null ? '' : jsonEncode(res.body),
      res.status,
      headers: {
        Headers.contentTypeHeader: [res.status >= 400 ? 'application/problem+json' : 'application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

/// Pumps the whole app against [backend], with tokens kept in memory.
Future<TokenStore> pumpApp(WidgetTester tester, FakeBackend backend, {TokenStore? tokens, List<Override> overrides = const []}) async {
  final store = tokens ?? MemoryTokenStore();
  final dio = Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = backend;
  await tester.pumpWidget(ProviderScope(
    overrides: [
      tokenStoreProvider.overrideWithValue(store),
      dioProvider.overrideWithValue(dio),
      ...overrides,
    ],
    child: const GameLoungeApp(),
  ));
  await tester.pumpAndSettle();
  return store;
}

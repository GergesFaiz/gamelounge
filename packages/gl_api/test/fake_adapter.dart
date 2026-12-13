import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

class FakeResponse {
  FakeResponse(this.status, [this.body]);
  final int status;
  final Object? body;
}

/// Records every request and answers from [handler]. Throw a [DioException] from it to simulate network errors.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  FutureOr<FakeResponse> Function(RequestOptions r) handler;
  final requests = <RequestOptions>[];

  int count(String method, String path) => requests.where((r) => r.method == method && r.path == path).length;

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    requests.add(options);
    final res = await handler(options);
    final isProblem = res.status >= 400;
    return ResponseBody.fromString(
      res.body == null ? '' : jsonEncode(res.body),
      res.status,
      headers: {
        Headers.contentTypeHeader: [isProblem ? 'application/problem+json' : 'application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, Object?> tokensJson(String access, String refresh) =>
    {'accessToken': access, 'refreshToken': refresh, 'expiresInSeconds': 900};

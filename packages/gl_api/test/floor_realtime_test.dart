import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:gl_api/gl_api.dart';
import 'package:test/test.dart';

const rs = '\x1e';

/// One fake WebSocket: the test plays the server.
class FakeFrames implements FrameChannel {
  final _in = StreamController<String>();
  final sent = <Map<String, Object?>>[];
  bool closed = false;

  @override
  Stream<String> get frames => _in.stream;

  @override
  void send(String frame) {
    for (final f in frame.split(rs).where((f) => f.isNotEmpty)) {
      sent.add(jsonDecode(f) as Map<String, Object?>);
    }
  }

  @override
  Future<void> close() async {
    closed = true;
    await _in.close();
  }

  void serverSends(Object msg) => _in.add('${jsonEncode(msg)}$rs');
  void serverDrops() => _in.close();

  /// Answers the handshake and the JoinBranch invocation.
  void accept() {
    serverSends(<String, Object?>{});
    scheduleMicrotask(() {
      final join = sent.lastWhere((m) => m['target'] == 'JoinBranch');
      serverSends({'type': 3, 'invocationId': join['invocationId'], 'result': null});
    });
  }
}

Map<String, Object?> device(String id, String status) =>
    {'deviceId': id, 'name': 'PS $id', 'kind': 'Ps5', 'status': status, 'session': null};

void main() {
  late List<FakeFrames> sockets;
  late List<Uri> uris;
  late bool refuse;

  SignalRFloorRealtime make({String token = 'tok'}) => SignalRFloorRealtime(
        baseUrl: 'https://api.example.com',
        accessToken: () async => token,
        connect: (uri) async {
          uris.add(uri);
          if (refuse) throw StateError('connection refused');
          final s = FakeFrames();
          sockets.add(s);
          return s;
        },
      );

  setUp(() {
    sockets = [];
    uris = [];
    refuse = false;
  });

  test('connects_with_token_handshakes_and_joins_branch', () {
    fakeAsync((async) {
      final rt = make();
      final statuses = <ConnectionStatus>[];
      rt.status().listen(statuses.add);

      rt.join('b1');
      async.flushMicrotasks();
      sockets.single.accept();
      async.flushMicrotasks();

      expect(uris.single.toString(), 'wss://api.example.com/hubs/floor?access_token=tok');
      expect(sockets.single.sent.first, {'protocol': 'json', 'version': 1});
      expect(sockets.single.sent[1], containsPair('target', 'JoinBranch'));
      expect(sockets.single.sent[1]['arguments'], ['b1']);
      expect(statuses, [ConnectionStatus.connecting, ConnectionStatus.connected]);
      rt.close();
    });
  });

  test('device_state_changed_is_parsed_and_emitted', () {
    fakeAsync((async) {
      final rt = make();
      final got = <DeviceStateDto>[];
      rt.deviceChanges().listen(got.add);
      rt.join('b1');
      async.flushMicrotasks();
      sockets.single.accept();
      async.flushMicrotasks();

      sockets.single.serverSends({'type': 6});
      sockets.single.serverSends({'type': 1, 'target': 'DeviceStateChanged', 'arguments': [device('d1', 'Running')]});
      async.flushMicrotasks();

      expect(got.single.deviceId, 'd1');
      expect(got.single.status, DeviceStatus.running);
      rt.close();
    });
  });

  test('order_placed_frame_emits_order', () {
    fakeAsync((async) {
      final rt = make();
      final got = <OrderDto>[];
      rt.orderChanges().listen(got.add);
      rt.join('b1');
      async.flushMicrotasks();
      sockets.single.accept();
      async.flushMicrotasks();

      final order = {
        'id': 'o1', 'deviceId': 'd1', 'deviceName': 'PS d1', 'sessionId': 's1', 'status': 'Pending', 'note': null,
        'rejectReason': null, 'rejectNote': null, 'total': 30, 'createdAtUtc': '2026-12-14T20:00:00Z', 'decidedAtUtc': null,
        'lines': [
          {'productId': 'p1', 'name': 'Tea', 'unitPrice': 10, 'quantity': 3},
        ],
      };
      sockets.single.serverSends({'type': 1, 'target': 'OrderPlaced', 'arguments': [order]});
      sockets.single.serverSends({'type': 1, 'target': 'OrderUpdated', 'arguments': [{...order, 'status': 'Accepted'}]});
      sockets.single.serverSends({'type': 1, 'target': 'OrderPlaced', 'arguments': ['garbage']});
      async.flushMicrotasks();

      expect(got.map((o) => (o.id, o.status)), [('o1', OrderStatus.pending), ('o1', OrderStatus.accepted)]);
      expect(got.first.lines.single.quantity, 3);
      rt.close();
    });
  });

  test('dropped_connection_reports_reconnecting_then_reconnects_and_rejoins', () {
    fakeAsync((async) {
      final rt = make();
      final statuses = <ConnectionStatus>[];
      rt.status().listen(statuses.add);
      rt.join('b1');
      async.flushMicrotasks();
      sockets.single.accept();
      async.flushMicrotasks();

      sockets.single.serverDrops();
      async.flushMicrotasks();
      expect(statuses.last, ConnectionStatus.reconnecting);

      async.elapse(const Duration(seconds: 1));
      expect(sockets, hasLength(2));
      sockets.last.accept();
      async.flushMicrotasks();

      expect(sockets.last.sent[1]['arguments'], ['b1']);
      expect(statuses.last, ConnectionStatus.connected);
      rt.close();
    });
  });

  test('refused_connections_back_off_and_keep_trying', () {
    fakeAsync((async) {
      refuse = true;
      final rt = make();
      rt.join('b1');
      async.flushMicrotasks();
      expect(uris, hasLength(1));

      async.elapse(const Duration(seconds: 1));
      expect(uris, hasLength(2));
      async.elapse(const Duration(seconds: 2));
      expect(uris, hasLength(3));
      async.elapse(const Duration(seconds: 60));
      expect(uris.length, lessThan(15), reason: 'backs off to 10 s');

      refuse = false;
      async.elapse(const Duration(seconds: 10));
      sockets.last.accept();
      async.flushMicrotasks();
      expect(rt.current, ConnectionStatus.connected);
      rt.close();
    });
  });

  test('silent_server_for_30s_counts_as_dropped', () {
    fakeAsync((async) {
      final rt = make();
      rt.join('b1');
      async.flushMicrotasks();
      sockets.single.accept();
      async.flushMicrotasks();

      async.elapse(const Duration(seconds: 31));

      expect(sockets.first.closed, isTrue);
      expect(rt.current, isNot(ConnectionStatus.connected));
      rt.close();
    });
  });

  test('client_pings_every_15s_while_connected', () {
    fakeAsync((async) {
      final rt = make();
      rt.join('b1');
      async.flushMicrotasks();
      sockets.single.accept();
      async.flushMicrotasks();

      async.elapse(const Duration(seconds: 15));
      sockets.single.serverSends({'type': 6});
      async.flushMicrotasks();

      expect(sockets.single.sent.where((m) => m['type'] == 6), hasLength(1));
      rt.close();
    });
  });

  test('close_stops_reconnecting', () {
    fakeAsync((async) {
      final rt = make();
      rt.join('b1');
      async.flushMicrotasks();
      sockets.single.accept();
      async.flushMicrotasks();

      rt.close();
      async.flushMicrotasks();
      async.elapse(const Duration(minutes: 1));

      expect(sockets, hasLength(1));
      expect(rt.current, ConnectionStatus.closed);
    });
  });

  test('http_base_url_maps_to_ws', () {
    fakeAsync((async) {
      final rt = SignalRFloorRealtime(
        baseUrl: 'http://127.0.0.1:5080',
        accessToken: () async => 'a b',
        connect: (uri) async {
          uris.add(uri);
          return FakeFrames();
        },
      );
      rt.join('b1');
      async.flushMicrotasks();

      expect(uris.single.toString(), 'ws://127.0.0.1:5080/hubs/floor?access_token=a+b');
      rt.close();
    });
  });
}

import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'models.dart';

enum ConnectionStatus { connecting, connected, reconnecting, closed }

/// Live pushes for one branch's floor.
abstract class FloorRealtime {
  Stream<DeviceStateDto> deviceChanges();

  /// A QR order placed or decided (`OrderPlaced`, `OrderUpdated`).
  Stream<OrderDto> orderChanges();

  /// Emits on every change; [current] is the latest value.
  Stream<ConnectionStatus> status();
  ConnectionStatus get current;

  /// Starts (or keeps) the connection and subscribes to [branchId]; rejoins after every reconnect.
  Future<void> join(String branchId);

  Future<void> close();
}

/// One text WebSocket, reduced to what the SignalR JSON protocol needs.
abstract class FrameChannel {
  Stream<String> get frames;
  void send(String frame);
  Future<void> close();
}

typedef FrameConnector = Future<FrameChannel> Function(Uri uri);

Future<FrameChannel> webSocketConnector(Uri uri) async {
  final ch = WebSocketChannel.connect(uri);
  await ch.ready;
  return _WebSocketFrames(ch);
}

class _WebSocketFrames implements FrameChannel {
  _WebSocketFrames(this._ch);
  final WebSocketChannel _ch;

  @override
  Stream<String> get frames => _ch.stream.map((e) => e is String ? e : utf8.decode(e as List<int>));

  @override
  void send(String frame) => _ch.sink.add(frame);

  @override
  Future<void> close() => _ch.sink.close();
}

/// Minimal SignalR client: JSON hub protocol over WebSockets, negotiation skipped (the server allows it for WebSockets).
///
/// See docs/decisions/realtime.md for why this is not a third-party package.
class SignalRFloorRealtime implements FloorRealtime {
  SignalRFloorRealtime({
    required String baseUrl,
    required this._accessToken,
    this._connect = webSocketConnector,
    this.backoff = const [Duration(seconds: 1), Duration(seconds: 2), Duration(seconds: 5), Duration(seconds: 10)],
    this.pingInterval = const Duration(seconds: 15),
    this.serverTimeout = const Duration(seconds: 30),
  }) : _base = Uri.parse(baseUrl);

  final Uri _base;
  final Future<String?> Function() _accessToken;
  final FrameConnector _connect;
  final List<Duration> backoff;
  final Duration pingInterval;
  final Duration serverTimeout;

  static const _rs = '\x1e';

  final _changes = StreamController<DeviceStateDto>.broadcast();
  final _orders = StreamController<OrderDto>.broadcast();
  final _status = StreamController<ConnectionStatus>.broadcast();
  var _current = ConnectionStatus.connecting;
  String? _branchId;
  bool _running = false;
  bool _closed = false;
  int _invocation = 0;
  void Function()? _endSession;
  Completer<void>? _wait;
  Timer? _waitTimer;

  @override
  Stream<DeviceStateDto> deviceChanges() => _changes.stream;

  @override
  Stream<OrderDto> orderChanges() => _orders.stream;

  @override
  Stream<ConnectionStatus> status() => _status.stream;

  @override
  ConnectionStatus get current => _current;

  @override
  Future<void> join(String branchId) async {
    if (_closed) throw StateError('closed');
    final changed = _branchId != null && _branchId != branchId;
    _branchId = branchId;
    if (!_running) {
      _running = true;
      unawaited(_run());
    } else if (changed) {
      _endSession?.call(); // reconnects and joins the new branch
    }
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _endSession?.call();
    _waitTimer?.cancel();
    if (!(_wait?.isCompleted ?? true)) _wait!.complete();
    _setStatus(ConnectionStatus.closed);
    await _changes.close();
    await _orders.close();
    await _status.close();
  }

  Uri _hubUri(String? token) => _base.replace(
        scheme: _base.scheme == 'https' ? 'wss' : 'ws',
        path: '${_base.path.endsWith('/') ? _base.path.substring(0, _base.path.length - 1) : _base.path}/hubs/floor',
        queryParameters: token == null ? null : {'access_token': token},
      );

  void _setStatus(ConnectionStatus s) {
    if (s == _current && s != ConnectionStatus.connecting) return;
    _current = s;
    if (!_status.isClosed) _status.add(s);
  }

  Future<void> _run() async {
    var failures = 0;
    _setStatus(ConnectionStatus.connecting);
    while (!_closed) {
      var connected = false;
      try {
        final ch = await _connect(_hubUri(await _accessToken()));
        if (_closed) {
          await ch.close();
          break;
        }
        connected = await _session(ch);
      } on Object {
        // Refused, unauthorized or offline: retry below.
      }
      if (_closed) break;
      failures = connected ? 1 : failures + 1;
      _setStatus(ConnectionStatus.reconnecting);
      await _sleep(backoff[(failures - 1).clamp(0, backoff.length - 1)]);
    }
  }

  Future<void> _sleep(Duration d) {
    final c = _wait = Completer<void>();
    _waitTimer = Timer(d, () {
      if (!c.isCompleted) c.complete();
    });
    return c.future;
  }

  /// Runs one connection until it ends; true if it got as far as joining the branch.
  Future<bool> _session(FrameChannel ch) async {
    final ended = Completer<void>();
    void end() {
      if (!ended.isCompleted) ended.complete();
    }

    _endSession = end;
    var joined = false;
    var handshook = false;
    Timer? silence;
    Timer? ping;
    void heardFromServer() {
      silence?.cancel();
      silence = Timer(serverTimeout, end);
    }

    final joinId = '${++_invocation}';
    heardFromServer();
    final sub = ch.frames.listen(
      (data) {
        heardFromServer();
        for (final frame in data.split(_rs)) {
          if (frame.isEmpty) continue;
          final Map<String, dynamic> m;
          try {
            m = jsonDecode(frame) as Map<String, dynamic>;
          } on Object {
            continue;
          }
          if (!handshook) {
            handshook = true;
            if (m['error'] != null) end();
            continue;
          }
          switch (m['type']) {
            case 1 when m['target'] == 'DeviceStateChanged':
              try {
                final args = m['arguments'] as List<dynamic>;
                _changes.add(DeviceStateDto.fromJson(args.first as Map<String, dynamic>));
              } on Object {
                // A payload this version cannot read is skipped; the next snapshot reload corrects the floor.
              }
            case 1 when m['target'] == 'OrderPlaced' || m['target'] == 'OrderUpdated':
              try {
                final args = m['arguments'] as List<dynamic>;
                _orders.add(OrderDto.fromJson(args.first as Map<String, dynamic>));
              } on Object {
                // Skipped like a device push: the next orders reload (reconnect or poll) corrects the panel.
              }
            case 3 when m['invocationId'] == joinId:
              if (m['error'] != null) {
                end();
              } else {
                joined = true;
                _setStatus(ConnectionStatus.connected);
                ping = Timer.periodic(pingInterval, (_) => ch.send('{"type":6}$_rs'));
              }
            case 7:
              end();
          }
        }
      },
      onDone: end,
      onError: (Object _) => end(),
    );

    ch.send('{"protocol":"json","version":1}$_rs');
    ch.send('${jsonEncode({'type': 1, 'target': 'JoinBranch', 'arguments': [_branchId], 'invocationId': joinId})}$_rs');

    await ended.future;
    _endSession = null;
    silence?.cancel();
    ping?.cancel();
    // Not awaited: neither result matters, and a socket's close can wait on a peer that is already gone.
    unawaited(sub.cancel());
    unawaited(ch.close().then((_) {}, onError: (Object _) {}));
    return joined;
  }
}

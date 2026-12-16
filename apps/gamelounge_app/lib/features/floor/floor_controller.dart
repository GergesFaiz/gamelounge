import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';

import '../../app/providers.dart';

class FloorState {
  const FloorState({required this.devices, required this.clock, required this.connection, this.reloads = 0});

  final List<DeviceStateDto> devices;

  /// From the latest snapshot. Pushes carry no server time, so they reuse it.
  final ServerClock clock;
  final ConnectionStatus connection;

  /// How many reloads succeeded (reconnects, polls, manual); other state follows these to resync itself.
  final int reloads;

  FloorState copyWith({List<DeviceStateDto>? devices, ServerClock? clock, ConnectionStatus? connection, int? reloads}) => FloorState(
      devices: devices ?? this.devices, clock: clock ?? this.clock, connection: connection ?? this.connection, reloads: reloads ?? this.reloads);
}

/// Poll interval while the realtime hub is down.
const floorPollInterval = Duration(seconds: 5);

final floorControllerProvider =
    AsyncNotifierProvider.autoDispose.family<FloorController, FloorState, String>(FloorController.new);

/// One branch's floor: a snapshot, then pushes merged in; the snapshot is reloaded on every (re)connect,
/// and polled every [floorPollInterval] while the hub is down.
class FloorController extends AsyncNotifier<FloorState> {
  FloorController(this.branchId);

  final String branchId;

  // Order pushes of the current connection, relayed on one stream that outlives a rebuild of this
  // controller. Never closed: it holds no resource, and its listeners cancel themselves.
  final _orderPushes = StreamController<OrderDto>.broadcast(sync: true);
  Timer? _poll;
  bool _loading = false;
  bool _reloadAgain = false;
  // Pushes that arrived while a snapshot was in flight; they may be newer than it.
  final List<DeviceStateDto> _pushedDuringLoad = [];

  /// QR orders placed or decided, from the same hub connection as the floor.
  Stream<OrderDto> get orderPushes => _orderPushes.stream;

  @override
  Future<FloorState> build() async {
    final rt = ref.read(floorRealtimeFactoryProvider)();
    final subs = [
      rt.deviceChanges().listen(_merge),
      rt.orderChanges().listen(_orderPushes.add),
      rt.status().listen(_onStatus),
    ];
    ref.onDispose(() {
      _poll?.cancel();
      for (final s in subs) {
        unawaited(s.cancel());
      }
      unawaited(rt.close());
    });

    // A till sync changes the floor without a push.
    ref.listen(tillSyncProvider, (_, _) => unawaited(reload()));

    final first = await _snapshot(rt.current);
    unawaited(rt.join(branchId));
    if (rt.current != ConnectionStatus.connected) _startPolling();
    return first;
  }

  Future<FloorState> _snapshot(ConnectionStatus connection) async {
    final snap = await ref.read(apiProvider).floor(branchId);
    return FloorState(
      devices: snap.devices,
      clock: ServerClock.fromSnapshot(serverNowUtc: snap.serverNowUtc, monotonic: ref.read(monotonicClockProvider)),
      connection: connection,
    );
  }

  /// Reloads the snapshot; on failure the last known floor stays on screen. A reload asked for while
  /// one is in flight (a reconnect during a hung poll) runs again once it ends, so it is never lost.
  Future<void> reload() async {
    final current = state.value;
    if (current == null) return;
    if (_loading) {
      _reloadAgain = true;
      return;
    }
    _loading = true;
    _pushedDuringLoad.clear();
    try {
      final fresh = await _snapshot(current.connection);
      final now = state.value;
      if (now != null) {
        state = AsyncData(_withDevices(fresh.copyWith(connection: now.connection, reloads: now.reloads + 1), _pushedDuringLoad));
      }
    } on SessionExpired {
      ref.read(authControllerProvider.notifier).sessionExpired();
    } on Exception {
      // Offline or server error: keep showing the last floor; the next poll or reconnect retries.
    } finally {
      _loading = false;
      _pushedDuringLoad.clear();
    }
    if (_reloadAgain) {
      _reloadAgain = false;
      await reload();
    }
  }

  void _merge(DeviceStateDto d) {
    final s = state.value;
    if (s == null) return;
    if (_loading) _pushedDuringLoad.add(d);
    state = AsyncData(_withDevices(s, [d]));
  }

  static FloorState _withDevices(FloorState s, List<DeviceStateDto> changes) {
    final devices = [...s.devices];
    for (final d in changes) {
      final i = devices.indexWhere((x) => x.deviceId == d.deviceId);
      if (i < 0) {
        devices.add(d);
      } else {
        devices[i] = d;
      }
    }
    return s.copyWith(devices: devices);
  }

  void _onStatus(ConnectionStatus c) {
    final s = state.value;
    if (s != null) state = AsyncData(s.copyWith(connection: c));
    if (c == ConnectionStatus.connected) {
      _poll?.cancel();
      _poll = null;
      // Pushes sent while we were away are lost: re-read the whole floor.
      unawaited(reload());
    } else if (c != ConnectionStatus.closed) {
      _startPolling();
    }
  }

  void _startPolling() => _poll ??= Timer.periodic(floorPollInterval, (_) => reload());
}

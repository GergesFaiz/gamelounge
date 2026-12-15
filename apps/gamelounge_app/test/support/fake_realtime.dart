import 'dart:async';

import 'package:gl_api/gl_api.dart';

class FakeRealtime implements FloorRealtime {
  final changes = StreamController<DeviceStateDto>.broadcast(sync: true);
  final orders = StreamController<OrderDto>.broadcast(sync: true);
  final statuses = StreamController<ConnectionStatus>.broadcast(sync: true);
  final joined = <String>[];
  var closed = false;
  @override
  ConnectionStatus current = ConnectionStatus.connecting;

  void set(ConnectionStatus s) {
    current = s;
    statuses.add(s);
  }

  @override
  Stream<DeviceStateDto> deviceChanges() => changes.stream;
  @override
  Stream<OrderDto> orderChanges() => orders.stream;
  @override
  Stream<ConnectionStatus> status() => statuses.stream;
  @override
  Future<void> join(String branchId) async => joined.add(branchId);
  @override
  Future<void> close() async => closed = true;
}

/// A device as the floor endpoint returns it; [startedAt] gives it a running session.
Json deviceJson(String id, {String status = 'Available', DateTime? startedAt, String kind = 'Ps5', int pendingOrders = 0}) => {
      'deviceId': id,
      'name': 'PS $id',
      'kind': kind,
      'status': status,
      'pendingOrders': pendingOrders,
      'session': startedAt == null
          ? null
          : {
              'sessionId': 's-$id',
              'status': status == 'Paused' ? 'Paused' : 'Running',
              'mode': 'Single',
              'controllers': 2,
              'segments': [
                {'deviceId': id, 'mode': 'Single', 'ratePerHour': 30, 'startedAtUtc': startedAt.toIso8601String(), 'endedAtUtc': null},
              ],
            },
    };

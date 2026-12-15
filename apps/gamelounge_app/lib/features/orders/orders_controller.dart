import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';

import '../../app/providers.dart';
import '../floor/floor_controller.dart';
import 'order_alert.dart';

final ordersControllerProvider =
    AsyncNotifierProvider.autoDispose.family<OrdersController, List<OrderDto>, String>(OrdersController.new);

/// The branch's orders waiting for a decision. Loaded once, kept current by hub pushes, and reloaded
/// whenever the floor reloads (a reconnect, or a poll while the hub is down), so an order placed while
/// this till was disconnected still arrives, with its alert.
class OrdersController extends AsyncNotifier<List<OrderDto>> {
  OrdersController(this.branchId);
  final String branchId;

  bool _loading = false;
  bool _reloadAgain = false;
  // Pushes that arrived while a list was in flight; they may be newer than it.
  final List<OrderDto> _pushedDuringLoad = [];

  @override
  Future<List<OrderDto>> build() async {
    final floor = ref.read(floorControllerProvider(branchId).notifier);
    final sub = floor.orderPushes.listen(_onPush);
    ref.onDispose(sub.cancel);
    ref.listen(floorControllerProvider(branchId).select((f) => f.value?.reloads), (before, after) {
      if (before != null && after != before) unawaited(reload());
    });
    final first = await _fetch();
    if (_reloadAgain) {
      // A reconnect arrived during the first fetch.
      _reloadAgain = false;
      unawaited(Future.microtask(reload));
    }
    return first;
  }

  Future<List<OrderDto>> _fetch() async {
    _loading = true;
    _pushedDuringLoad.clear();
    try {
      final list = await ref.read(apiProvider).orders(branchId);
      final merged = _merge(list, _pushedDuringLoad);
      _alertNew(merged);
      return merged;
    } finally {
      _loading = false;
      _pushedDuringLoad.clear();
    }
  }

  /// Reloads the list; on failure the last known list stays. A reload asked for while one is in flight
  /// (a reconnect during a hung fetch) runs again once it ends, so it is never lost.
  Future<void> reload() async {
    if (_loading) {
      _reloadAgain = true;
      return;
    }
    try {
      state = AsyncData(await _fetch());
    } on SessionExpired {
      ref.read(authControllerProvider.notifier).sessionExpired();
    } on Exception {
      // Offline or server error: the next floor reload retries.
    }
    if (_reloadAgain) {
      _reloadAgain = false;
      await reload();
    }
  }

  void _onPush(OrderDto o) {
    if (_loading) _pushedDuringLoad.add(o);
    final current = state.value;
    if (current == null) {
      // The first load failed: this push is the cue to try again (an alert needs the list).
      if (!_loading) unawaited(reload());
      return;
    }
    final merged = _merge(current, [o]);
    state = AsyncData(merged);
    _alertNew(merged);
  }

  /// Pending orders stay (oldest first); decided ones drop out.
  static List<OrderDto> _merge(List<OrderDto> base, List<OrderDto> changes) {
    final byId = {for (final o in base) o.id: o};
    for (final o in changes) {
      byId[o.id] = o;
    }
    return byId.values.where((o) => o.status == OrderStatus.pending).toList()..sort((a, b) => a.createdAtUtc.compareTo(b.createdAtUtc));
  }

  void _alertNew(List<OrderDto> pending) {
    final seen = ref.read(alertedOrdersProvider);
    final alert = ref.read(orderAlertProvider);
    for (final o in pending) {
      if (seen.add(o.id)) unawaited(alert.newOrder(o));
    }
  }

  /// Accepts [id] and takes it off the list. Another till deciding first (409 `notPending`) is not an
  /// error: the list reloads. Any other 409 reloads and rethrows, so the cashier sees the error and retries.
  Future<void> accept(String id) => _decide(id, () => ref.read(apiProvider).acceptOrder(id));

  Future<void> reject(String id, RejectReason reason, String? note) =>
      _decide(id, () => ref.read(apiProvider).rejectOrder(id, reason: reason, note: note));

  Future<void> _decide(String id, Future<OrderDto> Function() call) async {
    try {
      _onPush(await call());
    } on ApiError catch (e) {
      if (e.status != 409) rethrow;
      await reload();
      if (e.code != 'notPending') rethrow;
    }
  }
}

import 'dart:convert';

import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';

/// What [snapshot] looks like after [command]. Pure: the till's screens show the last server snapshot
/// with the queued commands applied on top. A command that no longer fits the snapshot changes nothing.
Json applyCommand(Json snapshot, Json command) {
  final s = jsonDecode(jsonEncode(snapshot)) as Json;
  final c = command;
  final at = c['atUtc'] as String;

  switch (c['type']) {
    case 'openShift':
      s['shift'] = {
        'id': c['shiftId'],
        'branchId': c['branchId'],
        'openedByUserId': c['byUserId'],
        'openedAtUtc': at,
        'openingCash': c['amount'],
        'expectedCash': c['amount'],
        'closedAtUtc': null,
      };
      s['payments'] = <String, Object?>{};
    case 'expense':
      _drawer(s, Money.zero - moneyOf(c['amount']));
    case 'closeShift':
      s['shift'] = null;
      s['payments'] = <String, Object?>{};
    case 'start':
      final device = deviceOf(s, c['deviceId']);
      if (device == null || device['session'] != null) break;
      device['status'] = 'Running';
      device['session'] = {
        'sessionId': c['sessionId'],
        'status': 'Running',
        'mode': c['mode'],
        'controllers': c['controllers'],
        'segments': [_segment(c['deviceId'], c['mode'], c['ratePerHour'], at)],
      };
      _list(s, 'sessions').add({'sessionId': c['sessionId'], 'items': <Object?>[]});
    case 'pause' || 'resume' || 'mode' || 'move':
      final device = deviceWith(s, c['sessionId']);
      if (device == null) break;
      _changeSession(s, device, c, at);
    case 'item':
      _item(s, c['sessionId'] as String, c['productId'] as String, c['quantity'] as int, c['unitPrice']);
    case 'accept' || 'reject':
      final order = orderOf(s, c['orderId']);
      if (order == null) break;
      _list(s, 'orders').remove(order);
      final device = deviceWith(s, order['sessionId']);
      if (device != null) device['pendingOrders'] = (device['pendingOrders'] as int) - 1;
      if (c['type'] == 'accept') {
        for (final line in (order['lines'] as List<dynamic>).cast<Json>()) {
          _add(
            s,
            order['sessionId'] as String,
            line['productId'] as String,
            line['name'] as String,
            line['unitPrice'],
            line['quantity'] as int,
            true,
          );
        }
      }
    case 'checkout':
      final device = deviceWith(s, c['sessionId']);
      if (device != null) _free(device);
      _list(s, 'sessions').removeWhere((x) => (x as Json)['sessionId'] == c['sessionId']);
      _list(s, 'orders').removeWhere((x) => (x as Json)['sessionId'] == c['sessionId']);
      _take(s, c);
    case 'sale':
      _take(s, c);
  }
  return s;
}

Money moneyOf(Object? v) => Money.fromJson((v ?? 0) as num);

List<dynamic> _list(Json s, String key) => s[key] as List<dynamic>;

Json? _find(Json s, String key, bool Function(Json) test) => _list(s, key).cast<Json>().where(test).firstOrNull;

Json? deviceOf(Json s, Object? id) => _find(s, 'devices', (d) => d['deviceId'] == id);

/// The device a session is on now.
Json? deviceWith(Json s, Object? sessionId) => _find(s, 'devices', (d) => (d['session'] as Json?)?['sessionId'] == sessionId);

Json? orderOf(Json s, Object? id) => _find(s, 'orders', (o) => o['id'] == id);

List<Json> itemsOf(Json s, Object? sessionId) =>
    ((_find(s, 'sessions', (x) => x['sessionId'] == sessionId)?['items'] ?? const <Object?>[]) as List<dynamic>).cast<Json>();

Json? productOf(Json s, Object? id) => _find(s, 'products', (p) => p['id'] == id);

Json _segment(Object? deviceId, Object? mode, Object? rate, String at) => {
  'deviceId': deviceId,
  'mode': mode,
  'ratePerHour': rate,
  'startedAtUtc': at,
  'endedAtUtc': null,
};

void _closeSegment(Json session, String at) {
  for (final segment in (session['segments'] as List<dynamic>).cast<Json>()) {
    segment['endedAtUtc'] ??= at;
  }
}

void _free(Json device) {
  device['status'] = 'Available';
  device['session'] = null;
  device['pendingOrders'] = 0;
}

void _changeSession(Json s, Json device, Json c, String at) {
  final session = device['session'] as Json;
  final segments = session['segments'] as List<dynamic>;
  final running = session['status'] == 'Running';
  void next(Object? deviceId) {
    _closeSegment(session, at);
    segments.add(_segment(deviceId, session['mode'], c['ratePerHour'], at));
  }

  switch (c['type']) {
    case 'pause':
      _closeSegment(session, at);
      session['status'] = 'Paused';
      device['status'] = 'Paused';
    case 'resume':
      if (running) return;
      next(device['deviceId']);
      session['status'] = 'Running';
      device['status'] = 'Running';
    case 'mode':
      if (session['mode'] == c['mode']) return;
      session['mode'] = c['mode'];
      if (running) next(device['deviceId']);
    case 'move':
      final target = deviceOf(s, c['deviceId']);
      if (target == null || target['session'] != null) return;
      if (running) next(target['deviceId']);
      target
        ..['status'] = device['status']
        ..['session'] = session
        ..['pendingOrders'] = device['pendingOrders'];
      _free(device);
  }
}

void _add(Json s, String sessionId, String productId, String name, Object? unitPrice, int quantity, bool fromOrder) {
  final session = _find(s, 'sessions', (x) => x['sessionId'] == sessionId);
  if (session == null) return;
  final items = session['items'] as List<dynamic>;
  final line = items
      .cast<Json>()
      .where((i) => i['productId'] == productId && moneyOf(i['unitPrice']) == moneyOf(unitPrice) && i['fromOrder'] == fromOrder)
      .firstOrNull;
  if (line == null) {
    items.add({'productId': productId, 'name': name, 'unitPrice': unitPrice, 'quantity': quantity, 'fromOrder': fromOrder});
  } else {
    line['quantity'] = (line['quantity'] as int) + quantity;
  }
}

void _item(Json s, String sessionId, String productId, int quantity, Object? unitPrice) {
  final product = productOf(s, productId);
  if (quantity > 0) {
    if (product != null) _add(s, sessionId, productId, product['name'] as String, unitPrice ?? product['price'], quantity, false);
    return;
  }
  final session = _find(s, 'sessions', (x) => x['sessionId'] == sessionId);
  if (session == null) return;
  final items = session['items'] as List<dynamic>;
  // Lines at today's price go first, as on the server.
  int rank(Json line) => moneyOf(line['unitPrice']) == moneyOf(product?['price']) ? 0 : 1;
  final lines = items.cast<Json>().where((i) => i['productId'] == productId).toList()..sort((a, b) => rank(a) - rank(b));
  var left = -quantity;
  for (final line in lines) {
    final held = line['quantity'] as int;
    final take = left < held ? left : held;
    line['quantity'] = held - take;
    left -= take;
    if (take == held) items.remove(line);
    if (left == 0) break;
  }
}

/// The payment totals per method of a checkout or sale: cash is what stays after change.
Map<String, Money> netPayments(Json command) {
  final byMethod = <String, Money>{};
  var paid = Money.zero;
  for (final p in ((command['payments'] ?? const <Object?>[]) as List<dynamic>).cast<Json>()) {
    final method = p['method'] as String;
    final amount = moneyOf(p['amount']);
    paid += amount;
    byMethod[method] = (byMethod[method] ?? Money.zero) + amount;
  }
  final cash = byMethod['Cash'];
  if (cash != null) byMethod['Cash'] = cash - (paid - moneyOf(command['total']));
  return byMethod..removeWhere((_, amount) => amount.isZero);
}

void _take(Json s, Json command) {
  if (s['shift'] == null) return;
  final payments = (s['payments'] ?? <String, Object?>{}) as Json;
  netPayments(command).forEach((method, amount) {
    payments[method] = (moneyOf(payments[method]) + amount).toJson();
    if (method == 'Cash') _drawer(s, amount);
  });
  s['payments'] = payments;
}

void _drawer(Json s, Money change) {
  final shift = s['shift'] as Json?;
  if (shift != null) shift['expectedCash'] = (moneyOf(shift['expectedCash']) + change).toJson();
}

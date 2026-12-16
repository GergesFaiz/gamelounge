import 'package:flutter/foundation.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';

import 'local_store.dart';
import 'till_projection.dart';

/// [version] moves whenever what the screens show may have changed without the server pushing it.
typedef TillStatus = ({bool offline, bool serverError, bool lost, int pending, int failed, int version});

/// Signing out would strand actions the server has not seen.
class TillBusy implements Exception {}

/// The action could not be saved on this device, so it was not done.
class TillStorageError implements Exception {}

/// A queued action the server refused when it was finally sent.
typedef FailedAction = ({String type, DateTime atUtc, String code});

/// A [GlApi] that keeps the cashier working with no server.
///
/// Everything the cashier does becomes a command. Online it is sent at once; offline it is checked against
/// the last snapshot, queued, and sent later, in order, under the same id. Screens read the snapshot with
/// the queue applied on top. Calls the till does not cover behave as in [GlApi].
class TillApi extends GlApi {
  TillApi({
    required super.dio,
    required super.tokens,
    required this.store,
    required this.deviceNow,
    this.monotonic = monotonicNow,
    this.alwaysTill = false,
  });

  final LocalStore store;

  /// The device clock: used only with no server since the app started, corrected by the last known offset.
  final DateTime Function() deviceNow;
  final MonotonicClock monotonic;

  /// A desktop is a till whoever signs in; a phone only when a cashier does.
  final bool alwaysTill;

  final status = ValueNotifier<TillStatus>((offline: false, serverError: false, lost: false, pending: 0, failed: 0, version: 0));

  static const _batch = 100;
  static const _tillFor = Duration(hours: 12);

  Json? _state;
  ServerClock? _clock;
  var _clockSuspect = false;
  var _offline = false;
  var _serverError = false;
  var _version = 0;
  Future<void> _tail = Future<void>.value();

  // ---- reads ------------------------------------------------------------------------------------

  @override
  Future<Me> me() async {
    try {
      final me = await _call(super.me);
      await _locked(() async => _remember(me));
      return me;
    } on ApiUnreachable {
      final cached = (await _load())['me'] as Json?;
      if (cached == null) rethrow;
      return Me.fromJson(cached);
    }
  }

  @override
  Future<List<Branch>> branches() async {
    try {
      final branches = await _call(super.branches);
      await _locked(() async {
        (await _load())['branches'] = [
          for (final b in branches) {'id': b.id, 'name': b.name, 'qrOrderingPaused': b.qrOrderingPaused},
        ];
        await _persist();
      });
      return branches;
    } on ApiUnreachable {
      final cached = (await _load())['branches'] as List<dynamic>?;
      if (cached == null) rethrow;
      return [for (final b in cached) Branch.fromJson(b as Json)];
    }
  }

  @override
  Future<FloorDto> floor(String branchId) => _locked(() async {
    final view = await _read(branchId);
    return FloorDto.fromJson({'serverNowUtc': _now().toIso8601String(), 'devices': view['devices']});
  });

  @override
  Future<List<Product>> products() async {
    final branchId = (await _load())['branch'] as String?;
    if (branchId == null) return super.products();
    return _locked(() async => [for (final p in (await _read(branchId))['products'] as List<dynamic>) Product.fromJson(p as Json)]);
  }

  @override
  Future<ShiftDto?> currentShift(String branchId) => _locked(() async {
    final shift = (await _read(branchId))['shift'] as Json?;
    return shift == null ? null : ShiftDto.fromJson(shift);
  });

  @override
  Future<List<OrderDto>> orders(String branchId, {bool all = false}) => all
      ? super.orders(branchId, all: true)
      : _locked(() async => [for (final o in (await _read(branchId))['orders'] as List<dynamic>) OrderDto.fromJson(o as Json)]);

  @override
  Future<BillDto> bill(String sessionId) => _locked(() async {
    final view = await _read(await _branchOf((v) => deviceWith(v, sessionId) != null));
    final now = _now();
    final time = _timeCost(view, sessionId, now);
    final items = _itemsTotal(view, sessionId);
    return BillDto(sessionId: sessionId, timeCost: time, itemsTotal: items, discount: Money.zero, total: time + items, serverNowUtc: now);
  });

  @override
  Future<List<SessionItem>> sessionItems(String sessionId) => _locked(() async {
    final view = await _read(await _branchOf((v) => deviceWith(v, sessionId) != null));
    return [for (final i in itemsOf(view, sessionId)) SessionItem.fromJson(i)];
  });

  // ---- actions ----------------------------------------------------------------------------------

  @override
  Future<SessionDto> startSession({
    required String deviceId,
    required String sessionId,
    required DeviceMode mode,
    required int controllers,
  }) => _locked(() async {
    final branchId = await _branchOf((v) => deviceOf(v, deviceId) != null);
    final view = await _act(
      branchId,
      (v) => {
        'type': 'start',
        'sessionId': sessionId,
        'deviceId': deviceId,
        'mode': mode.toJson(),
        'controllers': controllers,
        'ratePerHour': _rate(v, deviceId, mode),
      },
    );
    return _session(view, branchId, sessionId);
  });

  @override
  Future<SessionDto> pause(String sessionId) => _change(sessionId, (v, d) => {'type': 'pause'});

  @override
  Future<SessionDto> resume(String sessionId) => _change(sessionId, (v, d) {
    final session = d['session'] as Json;
    final last = (session['segments'] as List<dynamic>).last as Json;
    final mode = DeviceMode.fromJson(session['mode'] as String);
    // A pause does not change the agreed price.
    final same = last['deviceId'] == d['deviceId'] && DeviceMode.fromJson(last['mode'] as String) == mode;
    return {'type': 'resume', 'ratePerHour': same ? last['ratePerHour'] : _rate(v, d['deviceId'] as String, mode)};
  });

  @override
  Future<SessionDto> changeMode(String sessionId, DeviceMode mode) =>
      _change(sessionId, (v, d) => {'type': 'mode', 'mode': mode.toJson(), 'ratePerHour': _rate(v, d['deviceId'] as String, mode)});

  @override
  Future<SessionDto> move(String sessionId, String deviceId) => _change(sessionId, (v, d) {
    final mode = DeviceMode.fromJson((d['session'] as Json)['mode'] as String);
    return {'type': 'move', 'deviceId': deviceId, 'ratePerHour': _rate(v, deviceId, mode)};
  });

  @override
  Future<List<SessionItem>> addItem(String sessionId, {required String productId, required int quantity}) => _locked(() async {
    final branchId = await _branchOf((v) => deviceWith(v, sessionId) != null);
    final view = await _act(
      branchId,
      (v) => {
        'type': 'item',
        'sessionId': sessionId,
        'productId': productId,
        'quantity': quantity,
        if (quantity > 0) 'unitPrice': productOf(v, productId)?['price'],
      },
    );
    return [for (final i in itemsOf(view, sessionId)) SessionItem.fromJson(i)];
  });

  @override
  Future<OrderDto> acceptOrder(String id) => _decide(id, {'type': 'accept'}, OrderStatus.accepted);

  @override
  Future<OrderDto> rejectOrder(String id, {required RejectReason reason, String? note}) =>
      _decide(id, {'type': 'reject', 'reason': reason.toJson(), 'note': note}, OrderStatus.rejected);

  @override
  Future<ReceiptDto> checkout(String sessionId, {required Money discount, required List<PaymentLine> payments}) => _locked(() async {
    final branchId = await _branchOf((v) => deviceWith(v, sessionId) != null);
    var total = Money.zero;
    await _act(branchId, (v) {
      total = _timeCost(v, sessionId, _now()) + _itemsTotal(v, sessionId) - discount;
      return {
        'type': 'checkout',
        'sessionId': sessionId,
        'discount': discount.toJson(),
        'total': total.toJson(),
        'payments': [for (final p in payments) p.toJson()],
      };
    });
    final paid = payments.fold(Money.zero, (sum, p) => sum + p.amount);
    return ReceiptDto(sessionId: sessionId, total: total, paid: paid, change: paid - total, closedAtUtc: _now());
  });

  @override
  Future<SaleDto> createSale(
    String branchId, {
    required String saleId,
    required List<({String productId, int quantity})> lines,
    required Money discount,
    required List<PaymentLine> payments,
  }) => _locked(() async {
    var sold = <SaleLineDto>[];
    var total = Money.zero;
    await _act(branchId, (v) {
      sold = [
        for (final l in lines)
          SaleLineDto(
            productId: l.productId,
            name: productOf(v, l.productId)?['name'] as String? ?? '',
            unitPrice: moneyOf(productOf(v, l.productId)?['price']),
            quantity: l.quantity,
          ),
      ];
      total = sold.fold(Money.zero, (sum, l) => sum + Money(l.unitPrice.piasters * l.quantity)) - discount;
      return {
        'type': 'sale',
        'saleId': saleId,
        'lines': [
          for (final l in sold) {'productId': l.productId, 'quantity': l.quantity, 'unitPrice': l.unitPrice.toJson()},
        ],
        'discount': discount.toJson(),
        'total': total.toJson(),
        'payments': [for (final p in payments) p.toJson()],
      };
    });
    final paid = payments.fold(Money.zero, (sum, p) => sum + p.amount);
    return SaleDto(id: saleId, branchId: branchId, total: total, paid: paid, change: paid - total, createdAtUtc: _now(), lines: sold);
  });

  @override
  Future<ShiftDto> openShift(String branchId, Money openingCash) => _locked(() async {
    final view = await _act(
      branchId,
      (v) => {'type': 'openShift', 'shiftId': newGuid(), 'amount': openingCash.toJson(), 'branchId': branchId},
    );
    return ShiftDto.fromJson(view['shift'] as Json);
  });

  @override
  Future<ShiftDto> addExpense(String shiftId, {required Money amount, required String note}) => _locked(() async {
    final branchId = await _branchOf((v) => (v['shift'] as Json?)?['id'] == shiftId);
    final view = await _act(branchId, (v) => {'type': 'expense', 'shiftId': shiftId, 'amount': amount.toJson(), 'note': note});
    return ShiftDto.fromJson(view['shift'] as Json);
  });

  @override
  Future<ShiftSummaryDto> closeShift(String shiftId, Money countedCash) => _locked(() async {
    final branchId = await _branchOf((v) => (v['shift'] as Json?)?['id'] == shiftId);
    var before = <String, dynamic>{};
    await _act(branchId, (v) {
      before = v;
      return {'type': 'closeShift', 'shiftId': shiftId, 'amount': countedCash.toJson()};
    });
    final shift = before['shift'] as Json;
    final expected = moneyOf(shift['expectedCash']);
    return ShiftSummaryDto.fromJson({
      'shiftId': shiftId,
      'openingCash': shift['openingCash'],
      'expectedCash': expected.toJson(),
      'countedCash': countedCash.toJson(),
      'difference': (countedCash - expected).toJson(),
      'paymentsByMethod': before['payments'],
    });
  });

  // ---- sync -------------------------------------------------------------------------------------

  /// The refused actions of the signed-in shop, oldest first.
  Future<List<FailedAction>> failedActions() => _locked(
    () async => [
      for (final f in _failedMine())
        (
          type: (f['command'] as Json)['type'] as String,
          atUtc: DateTime.parse((f['command'] as Json)['atUtc'] as String),
          code: f['code'] as String? ?? '',
        ),
    ],
  );

  /// The cashier has seen them. The server keeps its own record for the reports.
  Future<void> clearFailed() => _locked(() async {
    final s = await _load();
    (s['failed'] as List<dynamic>).removeWhere((f) => (f as Json)['shopId'] == s['shopId']);
    await _persist();
  });

  /// Sends what is queued; with nothing queued, tells the server this till is here and refreshes.
  Future<void> tick() async {
    final s = await _load();
    final branchId = s['branch'] as String?;
    final me = s['me'] as Json?;
    if (branchId == null || me == null) return;
    final acted = DateTime.tryParse(s['actedAt'] as String? ?? '');
    final isTill = alwaysTill || Role.fromJson(me['role']) == Role.cashier || (acted != null && _now().difference(acted) < _tillFor);
    final version = _version;
    try {
      // Outside the lock: waiting out a dead connection must not freeze the cashier's next action.
      final snapshot = await _call(() => super.tillSnapshot(branchId, heartbeat: isTill));
      await _locked(() async {
        if (await _flush()) return;
        if (_version == version) _receive(branchId, snapshot);
        await _persist();
      });
    } on ApiUnreachable {
      // Still away; remember how far the clock got.
      await _locked(_persist);
    } on ApiError {
      await _locked(_persist);
    } finally {
      _publish();
    }
  }

  @override
  Future<void> logout() async {
    await _locked(() async {
      final s = await _load();
      try {
        await _flush();
      } on ApiUnreachable {
        // Counted below.
      } on SessionExpired {
        // Counted below.
      } on ApiError {
        // Counted below.
      }
      if (_mine().isNotEmpty) throw TillBusy();
      s
        ..remove('me')
        ..remove('branches')
        ..remove('branch');
      await _persist();
    });
    await super.logout();
  }

  // ---- plumbing ---------------------------------------------------------------------------------

  /// One queue operation at a time: two flushes must never send out of order.
  Future<T> _locked<T>(Future<T> Function() body) {
    final run = _tail.then((_) => body());
    _tail = run.then<void>((_) {}, onError: (Object _) {});
    return run.whenComplete(_publish);
  }

  Future<Json> _load() async {
    if (_state == null) {
      final read = await store.read() ?? <String, dynamic>{};
      _state ??= read
        ..putIfAbsent('snapshots', () => <String, dynamic>{})
        ..putIfAbsent('queue', () => <dynamic>[])
        ..putIfAbsent('failed', () => <dynamic>[]);
    }
    return _state!;
  }

  /// False when the device would not take it. After the server has applied something that changes nothing:
  /// the old queue on disk is resent under the same ids.
  Future<bool> _persist() async {
    final s = await _load();
    if (_clock != null) s['lastSeen'] = _now().toIso8601String();
    for (var attempt = 1; attempt <= 3; attempt++) {
      try {
        await store.write(s);
        return true;
      } on Exception {
        await Future<void>.delayed(Duration.zero); // a scanner or indexer can hold the file for a moment
      }
    }
    return false;
  }

  /// The cashier has read that the saved till could not be.
  Future<void> clearLost() => _locked(() async {
    (await _load()).remove('lost');
    await _persist();
  });

  Future<void> _remember(Me me) async {
    final s = await _load();
    if (s['shopId'] != me.shopId) s.remove('branch');
    s['shopId'] = me.shopId;
    s['me'] = <String, dynamic>{'userId': me.userId, 'shopId': me.shopId, 'name': me.name, 'role': me.role.toJson()};
    await _persist();
  }

  List<dynamic> get _queue => _state!['queue'] as List<dynamic>;

  /// The queued commands of the signed-in shop; another shop's wait for its own sign-in.
  List<Json> _mine() => _queue.cast<Json>().where((q) => q['shopId'] == _state!['shopId']).toList();

  List<Json> _failedMine() => (_state!['failed'] as List<dynamic>).cast<Json>().where((f) => f['shopId'] == _state!['shopId']).toList();

  void _publish() {
    if (_state == null) return;
    status.value = (
      offline: _offline,
      serverError: _serverError,
      lost: _state!['lost'] == true,
      pending: _mine().length,
      failed: _failedMine().length,
      version: _version,
    );
  }

  /// Runs a server call, noting whether the server answers. A server error counts as no answer.
  Future<T> _call<T>(Future<T> Function() call) async {
    try {
      final result = await call();
      _online(true);
      _serverError = false;
      return result;
    } on ApiUnreachable {
      _online(false);
      _serverError = false;
      rethrow;
    } on ApiError catch (e) {
      if (e.status < 500) rethrow;
      _online(false);
      _serverError = true;
      throw ApiUnreachable(e);
    }
  }

  void _online(bool online) {
    if (online && _offline) _version++;
    _offline = !online;
  }

  /// Server time now: anchored on the last snapshot, or after a restart with no server, on the device clock
  /// plus the last offset, never earlier than the last moment this till saw.
  DateTime _now() {
    if (_clock == null) {
      var now = deviceNow().toUtc().add(Duration(milliseconds: _state?['offsetMs'] as int? ?? 0));
      final lastSeen = DateTime.tryParse(_state?['lastSeen'] as String? ?? '');
      if (lastSeen != null && now.isBefore(lastSeen)) {
        _clockSuspect = now.isBefore(lastSeen.subtract(const Duration(minutes: 1)));
        now = lastSeen;
      }
      _clock = ServerClock.fromSnapshot(serverNowUtc: now, monotonic: monotonic);
    }
    return _clock!.nowUtc();
  }

  void _receive(String branchId, Json snapshot) {
    final serverNow = DateTime.parse(snapshot['serverNowUtc'] as String).toUtc();
    _clock = ServerClock.fromSnapshot(serverNowUtc: serverNow, monotonic: monotonic);
    _clockSuspect = false;
    _state!['offsetMs'] = serverNow.difference(deviceNow().toUtc()).inMilliseconds;
    (_state!['snapshots'] as Json)[branchId] = snapshot;
  }

  Json? _view(String branchId) {
    var view = (_state!['snapshots'] as Json)[branchId] as Json?;
    if (view == null) return null;
    for (final q in _mine()) {
      if (q['branchId'] == branchId) view = applyCommand(view!, q['command'] as Json);
    }
    return view;
  }

  /// The branch whose view satisfies [has]; the one on screen otherwise.
  Future<String> _branchOf(bool Function(Json view) has) async {
    final s = await _load();
    final current = s['branch'] as String?;
    for (final id in [?current, ...(s['snapshots'] as Json).keys]) {
      final view = _view(id);
      if (view != null && has(view)) return id;
    }
    return current ?? (throw const ApiError(404));
  }

  /// The freshest view there is: sends what waits, else re-reads the snapshot, else uses the last one.
  Future<Json> _read(String branchId) async {
    final s = await _load();
    s['branch'] = branchId;
    if (!_offline || _view(branchId) == null) {
      try {
        final sent = await _flush();
        if (!sent || (s['snapshots'] as Json)[branchId] == null) {
          _receive(branchId, await _call(() => super.tillSnapshot(branchId, heartbeat: false)));
        }
        await _persist();
      } on ApiUnreachable {
        if (_view(branchId) == null) rethrow;
      } on ApiError {
        // The server refused the queue or the snapshot; the screens keep working on what the till has.
        if (_view(branchId) == null) rethrow;
      }
    }
    return _view(branchId)!;
  }

  /// Sends the queue in order. True when something was sent.
  Future<bool> _flush() async {
    await _load();
    var sent = false;
    var size = _batch;
    while (_mine().isNotEmpty) {
      final waiting = _mine();
      final branchId = waiting.first['branchId'] as String;
      final batch = waiting.takeWhile((q) => q['branchId'] == branchId).take(size).toList();
      final Json answer;
      try {
        answer = await _call(() => super.sendTillCommands(branchId, [for (final q in batch) q['command'] as Json]));
      } on ApiError catch (e) {
        // Only a request the server can never read is worth giving up on; anything else waits.
        if (e.status != 400 && e.status != 413 && e.status != 422) {
          _serverError = true;
          rethrow;
        }
        if (batch.length > 1) {
          size = 1; // one at a time, to find which one it is
          continue;
        }
        _queue.remove(batch.single);
        (_state!['failed'] as List<dynamic>).add(<String, dynamic>{...batch.single, 'code': 'invalid'});
        _version++;
        await _persist();
        continue;
      }
      final results = {for (final r in (answer['results'] as List<dynamic>).cast<Json>()) r['id']: r};
      for (final q in batch) {
        final result = results[(q['command'] as Json)['id']];
        _queue.remove(q);
        if (result?['outcome'] == 'rejected') (_state!['failed'] as List<dynamic>).add(<String, dynamic>{...q, 'code': result!['code']});
      }
      _receive(branchId, answer['snapshot'] as Json);
      _version++;
      sent = true;
      await _persist();
    }
    return sent;
  }

  /// Does one command: at once when the server answers, queued when it does not. Returns the view after it.
  Future<Json> _act(String branchId, Json Function(Json view) build) async {
    final before = await _read(branchId);
    final s = await _load();
    if (s['me'] == null) await _remember(await _call(super.me));
    final me = s['me'] as Json;
    final at = _now();
    final command = <String, dynamic>{
      'id': newGuid(),
      'atUtc': at.toIso8601String(),
      'byUserId': me['userId'],
      if (_clockSuspect) 'clockSuspect': true,
      ...build(before),
    };
    final entry = <String, dynamic>{'shopId': s['shopId'], 'branchId': branchId, 'command': command};

    if (!_offline && _mine().isEmpty) {
      // Stored before it is sent: a crash between the send and the answer resends it under the same id.
      _queue.add(entry);
      await _persist();
      try {
        final answer = await _call(
          () => super.sendTillCommands(branchId, [
            <String, dynamic>{...command, 'live': true},
          ]),
        );
        _queue.remove(entry);
        _receive(branchId, answer['snapshot'] as Json);
        _version++;
        await _persist();
        final result = (answer['results'] as List<dynamic>).cast<Json>().single;
        if (result['outcome'] == 'rejected') throw _refusal(result['code'] as String?, result['detail'] as String?);
        _acted(s, at);
        await _persist();
        return _view(branchId)!;
      } on ApiUnreachable {
        _queue.remove(entry); // checked against the local view below, then queued
      } on Exception {
        // The cashier is told it failed, so it must not be sent again later.
        _queue.remove(entry);
        await _persist();
        rethrow;
      }
    }

    _check(_view(branchId)!, command, me);
    _queue.add(entry);
    _acted(s, at);
    if (!await _persist()) {
      _queue.remove(entry);
      throw TillStorageError();
    }
    _version++;
    return _view(branchId)!;
  }

  /// A device someone works the floor on is a till, whoever is signed in.
  void _acted(Json s, DateTime at) => s['actedAt'] = at.toIso8601String();

  static ApiError _refusal(String? code, [String? detail]) => ApiError(
    switch (code) {
      'forbidden' => 403,
      'invalid' || 'unpriced' => 422,
      'notFound' => 404,
      _ => 409,
    },
    code: code,
    detail: detail,
  );

  /// What the server would refuse, refused here, so the cashier learns it while the customer is still there.
  void _check(Json view, Json c, Json me) {
    Never no(String code) => throw _refusal(code);
    final cashier = Role.fromJson(me['role']) == Role.cashier;
    final shift = view['shift'] as Json?;

    void money() {
      if (shift == null) no('noShift');
      if (moneyOf(c['discount']) > Money.zero && cashier) no('forbidden');
      final total = moneyOf(c['total']);
      var paid = Money.zero;
      var nonCash = Money.zero;
      for (final p in (c['payments'] as List<dynamic>).cast<Json>()) {
        paid += moneyOf(p['amount']);
        if (p['method'] != 'Cash') nonCash += moneyOf(p['amount']);
      }
      if (total.isNegative || nonCash > total || paid < total) no('invalid');
    }

    void free(Object? deviceId) {
      final device = deviceOf(view, deviceId) ?? no('notFound');
      final session = device['session'] as Json?;
      if (session != null && session['sessionId'] != c['sessionId']) no('deviceBusy');
      if (moneyOf(c['ratePerHour']) <= Money.zero) no('unpriced');
    }

    switch (c['type']) {
      case 'start':
        free(c['deviceId']);
      case 'move':
        if (deviceWith(view, c['sessionId']) == null) no('notFound');
        free(c['deviceId']);
      case 'pause' || 'resume' || 'mode' || 'item':
        if (deviceWith(view, c['sessionId']) == null) no('notFound');
        if (c['type'] == 'mode' && moneyOf(c['ratePerHour']) <= Money.zero) no('unpriced');
      case 'accept' || 'reject':
        if (orderOf(view, c['orderId']) == null) no('notPending');
      case 'checkout':
        if (deviceWith(view, c['sessionId']) == null) no('sessionClosed');
        if ((view['orders'] as List<dynamic>).any((o) => (o as Json)['sessionId'] == c['sessionId'])) no('pendingOrders');
        money();
      case 'sale':
        money();
      case 'openShift':
        if (shift != null) no('shiftOpen');
      case 'expense':
        if (shift == null) no('noShift');
      case 'closeShift':
        if (shift == null) no('noShift');
        if (cashier && shift['openedByUserId'] != me['userId']) no('forbidden');
        if ((view['devices'] as List<dynamic>).any((d) => (d as Json)['session'] != null)) no('activeSessions');
    }
  }

  num _rate(Json view, String deviceId, DeviceMode mode) {
    final rates = (view['rates'] as List<dynamic>).cast<Json>().where((r) => r['deviceId'] == deviceId).firstOrNull;
    return (rates?[mode.name] ?? 0) as num;
  }

  Money _timeCost(Json view, String sessionId, DateTime now) {
    final session = deviceWith(view, sessionId)?['session'] as Json?;
    if (session == null) return Money.zero;
    final segments = [for (final x in session['segments'] as List<dynamic>) Segment.fromJson(x as Json)];
    return Money(timeCostEgp(segments, now) * 100);
  }

  Money _itemsTotal(Json view, String sessionId) =>
      itemsOf(view, sessionId).fold(Money.zero, (sum, i) => sum + Money(moneyOf(i['unitPrice']).piasters * (i['quantity'] as int)));

  SessionDto _session(Json view, String branchId, String sessionId) {
    final device = deviceWith(view, sessionId) ?? (throw const ApiError(404));
    final session = device['session'] as Json;
    return SessionDto.fromJson({
      ...session,
      'id': sessionId,
      'deviceId': device['deviceId'],
      'branchId': branchId,
      'startedAtUtc': ((session['segments'] as List<dynamic>).first as Json)['startedAtUtc'],
    });
  }

  Future<SessionDto> _change(String sessionId, Json Function(Json view, Json device) build) => _locked(() async {
    final branchId = await _branchOf((v) => deviceWith(v, sessionId) != null);
    final view = await _act(branchId, (v) {
      final device = deviceWith(v, sessionId) ?? (throw _refusal('notFound'));
      return {'sessionId': sessionId, ...build(v, device)};
    });
    return _session(view, branchId, sessionId);
  });

  Future<OrderDto> _decide(String orderId, Json fields, OrderStatus outcome) => _locked(() async {
    final branchId = await _branchOf((v) => orderOf(v, orderId) != null);
    var order = <String, dynamic>{};
    await _act(branchId, (v) {
      order = orderOf(v, orderId) ?? (throw _refusal('notPending'));
      return {'orderId': orderId, ...fields};
    });
    return OrderDto.fromJson({
      ...order,
      'status': outcome.name,
      'rejectReason': fields['reason'],
      'rejectNote': fields['note'],
      'decidedAtUtc': _now().toIso8601String(),
    });
  });
}

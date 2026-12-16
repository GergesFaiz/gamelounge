import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

import 'fake_adapter.dart';

/// Every operation in the backend's committed OpenAPI contract has exactly one GlApi method,
/// and each method really calls the route its table entry claims.
void main() {
  final doc = jsonDecode(File('../../contracts/openapi.v1.json').readAsStringSync()) as Map<String, dynamic>;
  final contractOps = <String>{
    for (final p in (doc['paths'] as Map<String, dynamic>).entries)
      // The customer page calls /api/public/ itself; the app never does, so GlApi has no method for it.
      if (!p.key.startsWith('/api/public/'))
        for (final m in (p.value as Map<String, dynamic>).keys) '${m.toUpperCase()} ${p.key}',
  };

  test('route_table_matches_contract', () {
    expect(GlApi.routes.keys.toSet().difference(contractOps), isEmpty, reason: 'routes not in contract');
    expect(contractOps.difference(GlApi.routes.keys.toSet()), isEmpty, reason: 'contract routes without a method');
  });

  test('each_method_calls_its_route', () async {
    final adapter = FakeAdapter((r) => FakeResponse(200, <String, Object?>{}));
    final tokens = MemoryTokenStore();
    await tokens.write(const AuthTokens(accessToken: 'a', refreshToken: 'r'));
    final api = GlApi(dio: Dio(BaseOptions(baseUrl: 'http://api.test'))..httpClientAdapter = adapter, tokens: tokens);
    const id = '00000000-0000-0000-0000-000000000001';
    final day = DateTime(2027, 1, 15);

    final calls = <String, Future<Object?> Function()>{
      'registerShop': () => api.registerShop(shopName: 's', ownerName: 'o', phone: '01012345678', password: 'p'),
      'login': () => api.login('01012345678', 'p'),
      'refresh': () => api.refresh('r'),
      'logout': () => api.logout(),
      'me': () => api.me(),
      'branches': () => api.branches(),
      'createBranch': () => api.createBranch('Main'),
      'staff': () => api.staff(),
      'createStaff': () => api.createStaff(name: 'n', phone: '01012345678', password: 'p', role: Role.cashier, monthlySalary: Money.zero),
      'patchStaff': () => api.patchStaff(id, name: 'n'),
      'devices': () => api.devices(id),
      'createDevice': () => api.createDevice(id, name: 'PS5', kind: DeviceKind.ps5),
      'patchDevice': () => api.patchDevice(id, isActive: false),
      'setRates': () => api.setRates(id, single: Money.zero, multi: Money.zero),
      'createOrderCode': () => api.createOrderCode(id),
      'deleteOrderCode': () => api.deleteOrderCode(id),
      'orderCodes': () => api.orderCodes(id),
      'setQrOrderingPaused': () => api.setQrOrderingPaused(id, true),
      'startSession': () => api.startSession(deviceId: id, sessionId: id, mode: DeviceMode.single, controllers: 2),
      'bill': () => api.bill(id),
      'pause': () => api.pause(id),
      'resume': () => api.resume(id),
      'changeMode': () => api.changeMode(id, DeviceMode.multi),
      'move': () => api.move(id, id),
      'checkout': () => api.checkout(id, discount: Money.zero, payments: const []),
      'sessionItems': () => api.sessionItems(id),
      'addItem': () => api.addItem(id, productId: id, quantity: 1),
      'createSale': () => api.createSale(id, saleId: id, lines: const [], discount: Money.zero, payments: const []),
      'products': () => api.products(),
      'createProduct': () => api.createProduct(name: 'Pepsi', price: Money.zero),
      'patchProduct': () => api.patchProduct(id, isActive: false),
      'openShift': () => api.openShift(id, Money.zero),
      'currentShift': () => api.currentShift(id),
      'addExpense': () => api.addExpense(id, amount: Money.zero, note: 'n'),
      'closeShift': () => api.closeShift(id, Money.zero),
      'recordAttendance': () => api.recordAttendance(id, date: day, status: AttendanceStatus.present),
      'giveAdvance': () => api.giveAdvance(id, amount: Money.zero, note: 'n', payFromDrawer: false),
      'payroll': () => api.payroll(id, year: 2027, month: 1),
      'revenue': () => api.revenue(from: day, to: day, groupBy: RevenueGroupBy.day),
      'shiftReport': () => api.shiftReport(from: day, to: day),
      'voids': () => api.voids(from: day, to: day),
      'orders': () => api.orders(id),
      'acceptOrder': () => api.acceptOrder(id),
      'rejectOrder': () => api.rejectOrder(id, reason: RejectReason.outOfStock),
      'floor': () => api.floor(id),
      'tillSnapshot': () => api.tillSnapshot(id, heartbeat: true),
      'sendTillCommands': () => api.sendTillCommands(id, const []),
      'flags': () => api.flags(from: day, to: day),
    };

    expect(calls.keys.toSet(), GlApi.routes.values.toSet(), reason: 'one invocation per route-table method');

    for (final entry in GlApi.routes.entries) {
      adapter.requests.clear();
      try {
        await calls[entry.value]!();
      } catch (_) {
        // The empty canned body may not parse; only the request matters here.
      }
      final r = adapter.requests.first;
      final pattern = RegExp('^${entry.key.split(' ')[1].replaceAll(RegExp(r'\{[^}]+\}'), '[^/]+')}\$');
      expect('${r.method} ${pattern.hasMatch(r.path)}', '${entry.key.split(' ')[0]} true',
          reason: '${entry.value} called ${r.method} ${r.path}, table says ${entry.key}');
    }
  });
}

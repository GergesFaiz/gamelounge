@Tags(['live'])
library;

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

/// Runs against a real API (GL_LIVE_API): the SignalR client must receive a push for a session it did not start.
void main() {
  final base = Platform.environment['GL_LIVE_API'] ?? 'http://127.0.0.1:5080';

  test('live_push_reaches_signalr_client', () async {
    final tokens = MemoryTokenStore();
    final api = GlApi(dio: Dio(BaseOptions(baseUrl: base)), tokens: tokens);
    final phone = '011${DateTime.now().microsecondsSinceEpoch % 100000000}'.padRight(11, '0').substring(0, 11);
    await api.registerShop(shopName: 'Live', ownerName: 'Owner', phone: phone, password: 'Passw0rd!');
    final branch = await api.createBranch('Main');
    final device = await api.createDevice(branch.id, name: 'PS 1', kind: DeviceKind.ps5);
    await api.setRates(device.id, single: const Money(3000), multi: const Money(4500));

    final rt = SignalRFloorRealtime(baseUrl: base, accessToken: () async => (await tokens.read())?.accessToken);
    addTearDown(rt.close);
    final firstPush = rt.deviceChanges().first;
    await rt.join(branch.id);
    await rt.status().firstWhere((s) => s == ConnectionStatus.connected).timeout(const Duration(seconds: 10));

    await api.startSession(deviceId: device.id, sessionId: '0b7c7f3e-6d0a-4a51-9b9e-${DateTime.now().millisecondsSinceEpoch.toString().padLeft(12, '0').substring(0, 12)}', mode: DeviceMode.single, controllers: 2);
    final push = await firstPush.timeout(const Duration(seconds: 10));

    expect(push.deviceId, device.id);
    expect(push.status, DeviceStatus.running);
    expect(push.session, isNotNull);
  });
}

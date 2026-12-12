import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

void main() {
  test('device_clock_10_minutes_fast_reads_server_time', () {
    final server = DateTime.utc(2027, 1, 15, 10);
    var device = server.add(const Duration(minutes: 10));
    final clock = ServerClock.fromSnapshot(serverNowUtc: server, deviceNowUtc: device, deviceClock: () => device);

    expect(clock.nowUtc(), server);

    device = device.add(const Duration(seconds: 61));
    expect(clock.nowUtc(), server.add(const Duration(seconds: 61)));
  });

  test('device_clock_behind_reads_server_time', () {
    final server = DateTime.utc(2027, 1, 15, 10);
    final device = server.subtract(const Duration(hours: 3));
    final clock = ServerClock.fromSnapshot(serverNowUtc: server, deviceNowUtc: device, deviceClock: () => device);

    expect(clock.nowUtc(), server);
    expect(clock.nowUtc().isUtc, isTrue);
  });
}

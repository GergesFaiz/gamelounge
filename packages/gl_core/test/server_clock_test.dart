import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

void main() {
  final server = DateTime.utc(2027, 1, 15, 10);

  test('reads_server_time_and_advances_with_monotonic_time', () {
    var mono = const Duration(hours: 5); // arbitrary origin
    final clock = ServerClock.fromSnapshot(serverNowUtc: server, monotonic: () => mono);

    expect(clock.nowUtc(), server);
    mono += const Duration(seconds: 61);
    expect(clock.nowUtc(), server.add(const Duration(seconds: 61)));
    expect(clock.nowUtc().isUtc, isTrue);
  });

  test('default_monotonic_clock_moves_forward', () async {
    final clock = ServerClock.fromSnapshot(serverNowUtc: server);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(clock.nowUtc().isAfter(server), isTrue);
  });
}

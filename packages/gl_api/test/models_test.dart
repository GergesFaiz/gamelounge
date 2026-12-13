import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

void main() {
  test('floor_parses_devices_and_segments', () {
    final f = FloorDto.fromJson({
      'serverNowUtc': '2027-01-15T10:15:00Z',
      'devices': [
        {
          'deviceId': 'd1', 'name': 'PS5-1', 'kind': 'Ps5', 'status': 'Running',
          'session': {
            'sessionId': 's1', 'status': 'Running', 'mode': 'Multi', 'controllers': 4,
            'segments': [
              {'deviceId': 'd1', 'mode': 'Single', 'ratePerHour': 20, 'startedAtUtc': '2027-01-15T10:00:00Z', 'endedAtUtc': '2027-01-15T10:10:00Z'},
              {'deviceId': 'd1', 'mode': 'Multi', 'ratePerHour': 30, 'startedAtUtc': '2027-01-15T10:10:00Z', 'endedAtUtc': null},
            ],
          },
        },
        {'deviceId': 'd2', 'name': 'PC-1', 'kind': 'Pc', 'status': 'Disabled', 'session': null},
      ],
    });

    expect(f.serverNowUtc, DateTime.utc(2027, 1, 15, 10, 15));
    expect(f.devices.first.status, DeviceStatus.running);
    expect(f.devices.first.session!.segments, hasLength(2));
    expect(timeCostEgp(f.devices.first.session!.segments, f.serverNowUtc), 6); // 10m@20 + 5m@30 = 3.33+2.5 → 6
    expect(f.devices.last.status, DeviceStatus.disabled);
    expect(f.devices.last.kind, DeviceKind.pc);
  });

  test('open_shift_summary_has_null_count_and_difference', () {
    final s = ShiftSummaryDto.fromJson({
      'shiftId': 'x', 'openingCash': 100, 'expectedCash': 250.5, 'countedCash': null, 'difference': null,
      'paymentsByMethod': {'Cash': 150.5},
    });

    expect(s.expectedCash, const Money(25050));
    expect(s.countedCash, isNull);
    expect(s.difference, isNull);
    expect(s.paymentsByMethod[PaymentMethod.cash], const Money(15050));
  });

  test('bill_parses_money_and_server_time', () {
    final b = BillDto.fromJson({
      'sessionId': 's', 'timeCost': 10, 'itemsTotal': 15, 'discount': 0, 'total': 25, 'serverNowUtc': '2027-01-15T10:30:00Z',
    });
    expect(b.total, const Money(2500));
    expect(b.serverNowUtc.isUtc, isTrue);
  });
}

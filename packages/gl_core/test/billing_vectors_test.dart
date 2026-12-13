import 'dart:convert';
import 'dart:io';

import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

/// The same vectors the backend's BillingCalculator is tested against: client and server must agree.
void main() {
  final file = File('../../contracts/billing-vectors.json');
  final vectors = (jsonDecode(file.readAsStringSync()) as List<dynamic>).cast<Map<String, dynamic>>();

  test('vectors file is not empty', () => expect(vectors, isNotEmpty));

  for (final v in vectors) {
    test('vector ${v['name']}', () {
      final segments = (v['segments'] as List<dynamic>)
          .map((s) => Segment.fromJson(s as Map<String, dynamic>))
          .toList();
      final now = DateTime.parse(v['nowUtc'] as String);

      expect(timeCostEgp(segments, now), v['expectedTimeCost'] as int);
    });
  }

  test('fractional rate uses exact integer math', () {
    // 12.50/h for 1 h 1 s = 12.5035 → 13; float math could drift, piasters cannot.
    final s = Segment(
      deviceId: 'a',
      mode: DeviceMode.single,
      ratePerHour: const Money(1250),
      startedAtUtc: DateTime.utc(2027, 1, 1, 10),
      endedAtUtc: DateTime.utc(2027, 1, 1, 11, 0, 1),
    );
    expect(timeCostEgp([s], DateTime.utc(2027, 1, 1, 12)), 13);
  });
}

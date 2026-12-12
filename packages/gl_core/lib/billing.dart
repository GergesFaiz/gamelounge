import 'money.dart';

/// Device kinds as the API names them (`Ps5`, `Pc`, …).
enum DeviceKind {
  ps3,
  ps4,
  ps5,
  pc,
  billiard,
  room;

  static DeviceKind fromJson(String s) => values.byName(s.toLowerCase());
  String toJson() => name[0].toUpperCase() + name.substring(1);
}

enum DeviceMode {
  single,
  multi;

  static DeviceMode fromJson(String s) => values.byName(s.toLowerCase());
  String toJson() => name;
}

/// One stretch of play at one rate. Open while [endedAtUtc] is null.
class Segment {
  const Segment({
    required this.deviceId,
    required this.mode,
    required this.ratePerHour,
    required this.startedAtUtc,
    this.endedAtUtc,
  });

  factory Segment.fromJson(Map<String, dynamic> j) => Segment(
        deviceId: j['deviceId'] as String,
        mode: DeviceMode.fromJson(j['mode'] as String),
        ratePerHour: Money.fromJson(j['ratePerHour'] as num),
        startedAtUtc: DateTime.parse(j['startedAtUtc'] as String).toUtc(),
        endedAtUtc: j['endedAtUtc'] == null ? null : DateTime.parse(j['endedAtUtc'] as String).toUtc(),
      );

  final String deviceId;
  final DeviceMode mode;
  final Money ratePerHour;
  final DateTime startedAtUtc;
  final DateTime? endedAtUtc;
}

const _piastersPerPound = 100;
const _secondsPerHour = 3600;

/// Time cost in whole EGP, matching the server: ceil(Σ rate × seconds / 3600), and 0 only when no
/// time elapsed. Open segments run to [nowUtc]; whole seconds; negative durations count as 0.
/// Integer arithmetic only (piaster-seconds), so it cannot drift from the server.
int timeCostEgp(List<Segment> segments, DateTime nowUtc) {
  var totalSeconds = 0;
  var piasterSeconds = 0;
  for (final s in segments) {
    final end = s.endedAtUtc ?? nowUtc;
    final seconds = end.difference(s.startedAtUtc).inSeconds;
    if (seconds <= 0) continue;
    totalSeconds += seconds;
    piasterSeconds += s.ratePerHour.piasters * seconds;
  }
  if (totalSeconds == 0) return 0;
  const divisor = _piastersPerPound * _secondsPerHour;
  return (piasterSeconds + divisor - 1) ~/ divisor;
}

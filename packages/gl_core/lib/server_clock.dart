/// Server time as seen from this device: `serverNow = deviceNow + offset`, with the offset measured
/// from a snapshot's `serverNowUtc`. Timers and bills use this, never the raw device clock.
class ServerClock {
  ServerClock.fromSnapshot({
    required DateTime serverNowUtc,
    required DateTime deviceNowUtc,
    DateTime Function()? deviceClock,
  })  : offset = serverNowUtc.difference(deviceNowUtc),
        _deviceClock = deviceClock ?? DateTime.now;

  final Duration offset;
  final DateTime Function() _deviceClock;

  DateTime nowUtc() => _deviceClock().toUtc().add(offset);
}

/// Monotonic time since an arbitrary origin. Unlike the wall clock it never jumps when NTP or a
/// person corrects the device time.
typedef MonotonicClock = Duration Function();

final Stopwatch _sinceStart = Stopwatch()..start();

/// The process's monotonic clock.
Duration monotonicNow() => _sinceStart.elapsed;

/// Server time as seen from this device: the snapshot's `serverNowUtc` plus the monotonic time
/// since the snapshot arrived. The device's wall clock plays no part, so a wrong or corrected
/// device clock never moves timers or bills.
class ServerClock {
  ServerClock.fromSnapshot({required DateTime serverNowUtc, MonotonicClock monotonic = monotonicNow})
      : _anchor = serverNowUtc.toUtc(),
        _monotonic = monotonic,
        _anchorMonotonic = monotonic();

  final DateTime _anchor;
  final MonotonicClock _monotonic;
  final Duration _anchorMonotonic;

  DateTime nowUtc() => _anchor.add(_monotonic() - _anchorMonotonic);
}

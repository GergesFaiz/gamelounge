import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';

import '../../app/providers.dart';

/// The shop's calendar day on this device (the till runs in the shop's own time zone).
DateTime shopToday(DateTime Function() deviceClock) {
  final now = deviceClock().toLocal();
  return DateTime(now.year, now.month, now.day);
}

/// One point per day for the last 7 days, today last; days without sales are zero.
class DailyRevenue {
  const DailyRevenue(this.days, this.totals);
  final List<DateTime> days;
  final List<RevenueRow?> totals;
}

final last7DaysRevenueProvider = FutureProvider.autoDispose<DailyRevenue>((ref) async {
  final today = shopToday(ref.watch(deviceClockProvider));
  final days = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day - i)];
  final report = await ref.watch(apiProvider).revenue(from: days.first, to: today, groupBy: RevenueGroupBy.day);
  final byKey = {for (final r in report.rows) r.key: r};
  return DailyRevenue(days, [for (final d in days) byKey[formatApiDate(d)]]);
});

/// Items removed from bills plus orders rejected today.
final voidsTodayProvider = FutureProvider.autoDispose<int>((ref) async {
  final today = shopToday(ref.watch(deviceClockProvider));
  final r = await ref.watch(apiProvider).voids(from: today, to: today);
  return r.removedUnits + r.rejectedOrders;
});

final staffNamesProvider = FutureProvider.autoDispose<Map<String, String>>(
    (ref) async => {for (final s in await ref.watch(apiProvider).staff()) s.id: s.name});

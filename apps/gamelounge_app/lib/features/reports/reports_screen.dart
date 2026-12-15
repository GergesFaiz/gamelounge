import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../dashboard/dashboard_providers.dart';
import 'range_picker.dart';
import 'voids_tab.dart';

typedef RevenueQuery = ({DateTime from, DateTime to, RevenueGroupBy groupBy});

final revenueReportProvider = FutureProvider.autoDispose.family<RevenueReport, RevenueQuery>(
    (ref, q) => ref.watch(apiProvider).revenue(from: q.from, to: q.to, groupBy: q.groupBy));

final shiftReportProvider = FutureProvider.autoDispose.family<List<ShiftSummaryDto>, DayRange>(
    (ref, r) => ref.watch(apiProvider).shiftReport(from: r.from, to: r.to));

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  late final DateTime _today = shopToday(ref.read(deviceClockProvider));
  var _preset = RangePreset.last7;
  late DayRange _range = rangeFor(_preset, _today);

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final tabs = [
      (key: 'tab-day', label: t.tabByDay),
      (key: 'tab-deviceKind', label: t.tabByKind),
      (key: 'tab-paymentMethod', label: t.tabByMethod),
      (key: 'tab-shifts', label: t.tabShifts),
      (key: 'tab-voids', label: t.voidsTitle),
    ];
    return DefaultTabController(
      length: tabs.length,
      child: Scaffold(
        key: const Key('reports-screen'),
        appBar: AppBar(
          title: Text(t.reportsTitle),
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [for (final tab in tabs) Tab(key: Key(tab.key), text: tab.label)],
          ),
        ),
        body: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: RangePicker(
                preset: _preset,
                range: _range,
                today: _today,
                onChanged: (p, r) => setState(() {
                  _preset = p;
                  _range = r;
                }),
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  for (final g in RevenueGroupBy.values) _RevenueTab(query: (from: _range.from, to: _range.to, groupBy: g)),
                  _ShiftsTab(range: _range),
                  VoidsTab(range: _range),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RevenueTab extends ConsumerWidget {
  const _RevenueTab({required this.query});
  final RevenueQuery query;

  String _label(String key, GlLocalizations t, String lang) {
    switch (query.groupBy) {
      case RevenueGroupBy.day:
        final d = parseApiDate(key);
        return localizeDigits('${d.day}/${d.month}', lang);
      case RevenueGroupBy.deviceKind:
        try {
          return DeviceCard.kindLabel(DeviceKind.fromJson(key), t);
        } on Object {
          return key;
        }
      case RevenueGroupBy.paymentMethod:
        try {
          return switch (PaymentMethod.fromJson(key)) {
            PaymentMethod.cash => t.payCash,
            PaymentMethod.instaPay => t.payInstaPay,
            PaymentMethod.wallet => t.payWallet,
          };
        } on Object {
          return key;
        }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    return switch (ref.watch(revenueReportProvider(query))) {
      AsyncValue(:final RevenueReport value) when value.rows.isEmpty =>
        Center(child: Text(t.reportsEmpty, key: const Key('reports-empty'), style: const TextStyle(color: GlColors.textMuted))),
      AsyncValue(:final RevenueReport value) => _RevenueTable(
          report: value,
          label: (k) => _label(k, t, lang),
        ),
      AsyncValue(:final Object error) => Center(
          child: TextButton(
              onPressed: () => ref.invalidate(revenueReportProvider(query)), child: Text('${errorText(error, t)} · ${t.retry}'))),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

/// A table with one thin bar per row (one series: no legend). Values stay in text inks.
class _RevenueTable extends StatelessWidget {
  const _RevenueTable({required this.report, required this.label});
  final RevenueReport report;
  final String Function(String key) label;

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final max = report.rows.map((r) => r.total.piasters).fold(1, (a, b) => b > a ? b : a);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: ListTile(
            key: const Key('reports-total'),
            title: Text(t.checkoutTotal, style: const TextStyle(color: GlColors.textMuted)),
            trailing: MoneyText(report.grandTotal, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
        ),
        const SizedBox(height: 8),
        for (final r in report.rows)
          Padding(
            key: Key('report-row-${r.key}'),
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Expanded(child: Text(label(r.key))),
                  Text(t.reportsSessions(localizeDigits('${r.sessions}', lang)), style: const TextStyle(color: GlColors.textMuted, fontSize: 12)),
                  const SizedBox(width: 12),
                  MoneyText(r.total, style: const TextStyle(fontWeight: FontWeight.w700)),
                ]),
                const SizedBox(height: 6),
                LayoutBuilder(
                  builder: (context, c) => Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      height: 8,
                      width: c.maxWidth * (r.total.piasters / max).clamp(0.0, 1.0),
                      decoration: BoxDecoration(color: GlColors.chart, borderRadius: BorderRadius.circular(4)),
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _ShiftsTab extends ConsumerWidget {
  const _ShiftsTab({required this.range});
  final DayRange range;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    return switch (ref.watch(shiftReportProvider(range))) {
      AsyncValue(:final List<ShiftSummaryDto> value) when value.isEmpty =>
        Center(child: Text(t.shiftsEmpty, style: const TextStyle(color: GlColors.textMuted))),
      AsyncValue(:final List<ShiftSummaryDto> value) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            for (var i = 0; i < value.length; i++)
              Card(
                key: Key('shift-row-${value[i].shiftId}'),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(t.shiftLabel(localizeDigits('${i + 1}', lang)), style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(height: 6),
                      _kv(t.shiftExpectedCash, value[i].expectedCash),
                      if (value[i].countedCash != null) _kv(t.shiftCounted, value[i].countedCash!),
                      if (value[i].difference != null)
                        _kv(t.shiftDifference, value[i].difference!,
                            color: value[i].difference!.isZero
                                ? GlColors.teal
                                : value[i].difference!.isNegative
                                    ? GlColors.coral
                                    : GlColors.amber),
                    ],
                  ),
                ),
              ),
          ],
        ),
      AsyncValue(:final Object error) => Center(
          child: TextButton(onPressed: () => ref.invalidate(shiftReportProvider(range)), child: Text('${errorText(error, t)} · ${t.retry}'))),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  Widget _kv(String label, Money m, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(label, style: const TextStyle(color: GlColors.textMuted))),
          MoneyText(m, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
        ]),
      );
}

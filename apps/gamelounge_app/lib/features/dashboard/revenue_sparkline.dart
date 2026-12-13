import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'dashboard_providers.dart';

/// Seven days of revenue as one thin line. One series, so no legend; the hover tooltip and the
/// screen-reader label carry each day's value (text in text inks, never the series colour).
class RevenueSparkline extends ConsumerWidget {
  const RevenueSparkline({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final data = ref.watch(last7DaysRevenueProvider).value;
    if (data == null) return const SizedBox(height: 140);

    final values = [for (final r in data.totals) (r?.total ?? Money.zero).piasters / 100];
    final total = data.totals.fold(Money.zero, (a, r) => a + (r?.total ?? Money.zero));
    String day(int i) => localizeDigits('${data.days[i].day}/${data.days[i].month}', lang);
    final spoken = [for (var i = 0; i < values.length; i++) '${day(i)}: ${Money((values[i] * 100).round()).format(lang)}'].join('، ');

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(t.dashLast7, style: const TextStyle(color: GlColors.textMuted))),
              MoneyText(total, style: const TextStyle(color: GlColors.text, fontWeight: FontWeight.w700)),
            ]),
            const SizedBox(height: 12),
            Semantics(
              label: '${t.dashLast7}: $spoken',
              child: SizedBox(
                key: const Key('revenue-sparkline'),
                height: 96,
                child: Directionality(
                  // Time runs left to right even in Arabic, as on every calendar chart.
                  textDirection: TextDirection.ltr,
                  child: LineChart(
                    LineChartData(
                      minY: 0,
                      gridData: const FlGridData(show: false),
                      borderData: FlBorderData(show: false),
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: const AxisTitles(),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 20,
                            interval: 1,
                            getTitlesWidget: (v, meta) => SideTitleWidget(
                              meta: meta,
                              child: Text(day(v.toInt()), style: const TextStyle(color: GlColors.textMuted, fontSize: 10)),
                            ),
                          ),
                        ),
                      ),
                      lineTouchData: LineTouchData(
                        touchTooltipData: LineTouchTooltipData(
                          getTooltipColor: (_) => GlColors.surface,
                          getTooltipItems: (spots) => [
                            for (final s in spots)
                              LineTooltipItem(
                                '${day(s.x.toInt())}\n${Money((s.y * 100).round()).format(lang)}',
                                const TextStyle(color: GlColors.text, fontWeight: FontWeight.w700),
                              ),
                          ],
                        ),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          spots: [for (var i = 0; i < values.length; i++) FlSpot(i.toDouble(), values[i])],
                          color: GlColors.chart,
                          barWidth: 2,
                          isCurved: false,
                          dotData: FlDotData(
                            checkToShowDot: (spot, _) => spot.x == values.length - 1,
                            getDotPainter: (_, _, _, _) =>
                                FlDotCirclePainter(radius: 4, color: GlColors.chart, strokeWidth: 2, strokeColor: GlColors.surface),
                          ),
                          belowBarData: BarAreaData(show: true, color: GlColors.chart.withValues(alpha: 0.12)),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

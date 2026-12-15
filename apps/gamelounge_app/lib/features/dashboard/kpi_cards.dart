import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../floor/floor_controller.dart';
import '../shift/shift_providers.dart';
import 'dashboard_providers.dart';

/// Headline numbers: a stat tile each, no chart.
class KpiCards extends ConsumerWidget {
  const KpiCards({super.key, required this.branchId});
  final String branchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final revenue = ref.watch(last7DaysRevenueProvider);
    final shift = ref.watch(currentShiftProvider(branchId));
    final names = ref.watch(staffNamesProvider);
    final voids = ref.watch(voidsTodayProvider);
    final running = ref.watch(floorControllerProvider(branchId)
        .select((f) => f.value?.devices.where((d) => d.status == DeviceStatus.running || d.status == DeviceStatus.paused).length));

    String? money(AsyncValue<Money?> v) => v.whenOrNull(data: (m) => (m ?? Money.zero).format(lang));
    final todayTotal = revenue.whenData((r) => r.totals.last?.total);
    final cashier = shift.whenData((s) => s == null ? t.dashNoShift : names.value?[s.openedByUserId] ?? '—');

    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        _Tile(key: const Key('kpi-revenue'), icon: Icons.payments_outlined, label: t.dashRevenueToday, value: money(todayTotal)),
        _Tile(key: const Key('kpi-drawer'), icon: Icons.point_of_sale_rounded, label: t.dashDrawer, value: money(shift.whenData((s) => s?.expectedCash))),
        _Tile(
          key: const Key('kpi-running'),
          icon: Icons.sports_esports_rounded,
          label: t.dashRunning,
          value: running == null ? null : localizeDigits('$running', lang),
        ),
        _Tile(
          key: const Key('kpi-voids'),
          icon: Icons.remove_shopping_cart_outlined,
          label: t.voidsTitle,
          value: voids.whenOrNull(data: (n) => t.voidsToday(n)),
        ),
        _Tile(key: const Key('kpi-cashier'), icon: Icons.badge_outlined, label: t.dashCashier, value: cashier.value),
      ],
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.icon, required this.label, required this.value});
  final IconData icon;
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 220,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(icon, size: 18, color: GlColors.textMuted),
                  const SizedBox(width: 6),
                  Expanded(child: Text(label, style: const TextStyle(color: GlColors.textMuted))),
                ]),
                const SizedBox(height: 10),
                Text(
                  value ?? '—',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: GlColors.text, fontSize: 22, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          ),
        ),
      );
}

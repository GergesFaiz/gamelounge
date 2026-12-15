import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../auth/logout_button.dart';
import 'kpi_cards.dart';
import 'live_floor_view.dart';
import 'revenue_sparkline.dart';

/// The owner's and manager's live view of the shop.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final auth = ref.watch(authControllerProvider).value;
    final branchId = auth?.branchId;
    return Scaffold(
      key: const Key('dashboard-screen'),
      appBar: AppBar(
        title: Text(t.dashboardTitle),
        actions: [
          if (auth != null && auth.branches.length > 1)
            DropdownButton<String>(
              key: const Key('branch-switcher'),
              value: branchId,
              underline: const SizedBox.shrink(),
              items: [for (final b in auth.branches) DropdownMenuItem(value: b.id, child: Text(b.name))],
              onChanged: (id) {
                if (id != null) ref.read(authControllerProvider.notifier).selectBranch(id);
              },
            ),
          IconButton(
            key: const Key('nav-reports'),
            tooltip: t.navReports,
            icon: const Icon(Icons.bar_chart_rounded),
            onPressed: () => context.push('/reports'),
          ),
          IconButton(
            key: const Key('nav-qr'),
            tooltip: t.qrCodesTitle,
            icon: const Icon(Icons.qr_code_2_rounded),
            onPressed: () => context.push('/qr'),
          ),
          IconButton(
            key: const Key('nav-staff'),
            tooltip: t.navStaff,
            icon: const Icon(Icons.people_alt_outlined),
            onPressed: () => context.push('/staff'),
          ),
          IconButton(
            key: const Key('nav-floor'),
            tooltip: t.navFloor,
            icon: const Icon(Icons.grid_view_rounded),
            onPressed: () => context.go('/floor'),
          ),
          const LogoutButton(),
        ],
      ),
      body: branchId == null
          ? Center(child: Text(t.floorNoBranch))
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                KpiCards(branchId: branchId),
                const SizedBox(height: 12),
                const RevenueSparkline(),
                const SizedBox(height: 20),
                Text(t.dashLiveFloor, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 12),
                LiveFloorView(branchId: branchId),
              ],
            ),
    );
  }
}

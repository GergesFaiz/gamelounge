import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../auth/logout_button.dart';
import '../orders/orders_controller.dart';
import '../orders/orders_panel.dart';
import '../sale/quick_sale_sheet.dart';
import '../shift/shift_bar.dart';
import 'floor_controller.dart';
import 'live_device_card.dart';

/// The cashier's live floor: every device with its timer and running cost.
class FloorScreen extends ConsumerWidget {
  const FloorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final branchId = ref.watch(authControllerProvider.select((a) => a.value?.branchId));
    final canManage = ref.watch(authControllerProvider.select((a) => a.value?.role.canManage ?? false));
    return Scaffold(
      key: const Key('floor-screen'),
      appBar: AppBar(
        title: Text(t.floorTitle),
        actions: [
          if (branchId != null) _OrdersButton(branchId: branchId),
          if (branchId != null)
            IconButton(
              key: const Key('nav-quick-sale'),
              tooltip: t.quickSale,
              icon: const Icon(Icons.shopping_cart_rounded),
              onPressed: () => showQuickSaleSheet(context, branchId: branchId, canDiscount: canManage),
            ),
          if (canManage)
            IconButton(
              key: const Key('nav-dashboard'),
              tooltip: t.dashboardTitle,
              icon: const Icon(Icons.dashboard_rounded),
              onPressed: () => context.go('/dashboard'),
            ),
          IconButton(
            key: const Key('nav-shift'),
            tooltip: t.shiftTitle,
            icon: const Icon(Icons.point_of_sale_rounded),
            onPressed: () => context.push('/shift'),
          ),
          const LogoutButton(),
        ],
      ),
      body: branchId == null ? _Message(t.floorNoBranch) : _Floor(branchId: branchId),
    );
  }
}

/// Opens the orders panel; the badge counts the branch's pending orders. The alerts run app-wide
/// (`OrderAlertsHost`), not only while the floor is on screen.
class _OrdersButton extends ConsumerWidget {
  const _OrdersButton({required this.branchId});
  final String branchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final count = ref.watch(ordersControllerProvider(branchId).select((o) => o.value?.length ?? 0));
    return IconButton(
      key: const Key('nav-orders'),
      tooltip: t.ordersTitle,
      icon: Semantics(
        label: t.ordersPendingSemantics(count),
        child: Badge(
          isLabelVisible: count > 0,
          label: Text(localizeDigits('$count', lang)),
          child: const Icon(Icons.receipt_long_rounded),
        ),
      ),
      onPressed: () => showOrdersPanel(context, branchId: branchId),
    );
  }
}

class _Floor extends ConsumerWidget {
  const _Floor({required this.branchId});
  final String branchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final floor = ref.watch(floorControllerProvider(branchId));
    return switch (floor) {
      AsyncValue(:final FloorState value) => Column(
          children: [
            if (value.connection == ConnectionStatus.reconnecting) const _ReconnectingBanner(),
            ShiftBar(branchId: branchId),
            Expanded(
              child: value.devices.isEmpty
                  ? _Message(t.floorEmpty)
                  : GridView.builder(
                      padding: const EdgeInsets.all(16),
                      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 260,
                        mainAxisExtent: 176,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: value.devices.length,
                      itemBuilder: (context, i) => LiveDeviceCard(branchId: branchId, device: value.devices[i]),
                    ),
            ),
          ],
        ),
      AsyncValue(:final Object error, hasValue: false) => _Message(
          errorText(error, t),
          action: TextButton(onPressed: () => ref.invalidate(floorControllerProvider(branchId)), child: Text(t.retry)),
        ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}

class _ReconnectingBanner extends StatelessWidget {
  const _ReconnectingBanner();

  @override
  Widget build(BuildContext context) => Container(
        key: const Key('reconnecting-banner'),
        width: double.infinity,
        color: GlColors.amber.withValues(alpha: 0.18),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            const Icon(Icons.wifi_off_rounded, color: GlColors.amber, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(GlLocalizations.of(context).floorReconnecting, style: const TextStyle(color: GlColors.amber))),
          ],
        ),
      );
}

class _Message extends StatelessWidget {
  const _Message(this.text, {this.action});
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(text, textAlign: TextAlign.center, style: const TextStyle(color: GlColors.textMuted)),
              ?action,
            ],
          ),
        ),
      );
}

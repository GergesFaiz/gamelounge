import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../auth/logout_button.dart';
import '../shift/shift_bar.dart';
import 'floor_controller.dart';
import 'live.dart';
import 'session_actions_sheet.dart';
import 'start_session_sheet.dart';

/// The cashier's live floor: every device with its timer and running cost.
class FloorScreen extends ConsumerWidget {
  const FloorScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final branchId = ref.watch(authControllerProvider.select((a) => a.value?.branchId));
    return Scaffold(
      key: const Key('floor-screen'),
      appBar: AppBar(
        title: Text(t.floorTitle),
        actions: [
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
                        mainAxisExtent: 168,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                      ),
                      itemCount: value.devices.length,
                      itemBuilder: (context, i) => _LiveDeviceCard(branchId: branchId, device: value.devices[i]),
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

class _LiveDeviceCard extends ConsumerWidget {
  const _LiveDeviceCard({required this.branchId, required this.device});
  final String branchId;
  final DeviceStateDto device;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = device.session;
    Duration? elapsed;
    Money? accrued;
    if (session != null) {
      ref.watch(secondTickerProvider); // rebuild every second
      final clock = ref.watch(floorControllerProvider(branchId).select((f) => f.value?.clock));
      if (clock != null) {
        final now = clock.nowUtc();
        elapsed = session.elapsed(now);
        accrued = accruedOf(session, now);
      }
    }
    return DeviceCard(
      key: Key('device-${device.deviceId}'),
      name: device.name,
      kind: device.kind,
      state: visualStateOf(device.status),
      elapsed: elapsed,
      accrued: accrued,
      onTap: switch (device.status) {
        DeviceStatus.available => () => showStartSessionSheet(context, branchId: branchId, device: device),
        DeviceStatus.running || DeviceStatus.paused when session != null =>
          () => showSessionActionsSheet(context, branchId: branchId, deviceId: device.deviceId),
        _ => null,
      },
    );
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

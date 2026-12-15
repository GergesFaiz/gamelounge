import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'floor_controller.dart';
import 'live.dart';
import 'session_actions_sheet.dart';
import 'start_session_sheet.dart';

/// A device with its ticking timer and running cost. Taps open the session sheets unless [readOnly].
class LiveDeviceCard extends ConsumerWidget {
  const LiveDeviceCard({super.key, required this.branchId, required this.device, this.readOnly = false});
  final String branchId;
  final DeviceStateDto device;
  final bool readOnly;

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
      pendingOrders: device.pendingOrders,
      onTap: readOnly
          ? null
          : switch (device.status) {
        DeviceStatus.available => () => showStartSessionSheet(context, branchId: branchId, device: device),
        DeviceStatus.running || DeviceStatus.paused when session != null =>
          () => showSessionActionsSheet(context, branchId: branchId, deviceId: device.deviceId),
        _ => null,
      },
    );
  }
}


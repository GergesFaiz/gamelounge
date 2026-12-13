import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../floor/floor_controller.dart';
import '../floor/live_device_card.dart';

/// The branch floor, read-only, for owners watching from the dashboard.
class LiveFloorView extends ConsumerWidget {
  const LiveFloorView({super.key, required this.branchId});
  final String branchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final floor = ref.watch(floorControllerProvider(branchId));
    final devices = floor.value?.devices;
    if (devices == null) {
      return Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: floor.hasError
              ? Text(errorText(floor.error!, GlLocalizations.of(context)), style: const TextStyle(color: GlColors.textMuted))
              : const CircularProgressIndicator(),
        ),
      );
    }
    if (devices.isEmpty) return Text(GlLocalizations.of(context).floorEmpty, style: const TextStyle(color: GlColors.textMuted));
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 240,
        mainAxisExtent: 176,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
      ),
      itemCount: devices.length,
      itemBuilder: (context, i) => LiveDeviceCard(branchId: branchId, device: devices[i], readOnly: true),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../l10n/gen/gl_localizations.dart';
import '../theme.dart';

enum DeviceVisualState { available, running, paused, disabled }

extension DeviceVisualStateStyle on DeviceVisualState {
  Color get color => switch (this) {
        DeviceVisualState.available => GlColors.slate,
        DeviceVisualState.running => GlColors.teal,
        DeviceVisualState.paused => GlColors.amber,
        DeviceVisualState.disabled => GlColors.outline,
      };

  String label(GlLocalizations l) => switch (this) {
        DeviceVisualState.available => l.deviceAvailable,
        DeviceVisualState.running => l.deviceRunning,
        DeviceVisualState.paused => l.devicePaused,
        DeviceVisualState.disabled => l.deviceDisabled,
      };
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.state, {super.key});

  final DeviceVisualState state;

  @override
  Widget build(BuildContext context) {
    final c = state.color;
    return Container(
      padding: const EdgeInsetsDirectional.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: c.withValues(alpha: 0.6)),
      ),
      child: Text(
        state.label(GlLocalizations.of(context)),
        style: TextStyle(color: state == DeviceVisualState.disabled ? GlColors.textMuted : c, fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}

import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../l10n/gen/gl_localizations.dart';
import '../theme.dart';
import 'money_text.dart';
import 'status_chip.dart';

/// One device on the floor. [elapsed] and [accrued] show only for running or paused devices.
class DeviceCard extends StatelessWidget {
  const DeviceCard({
    super.key,
    required this.name,
    required this.kind,
    required this.state,
    this.elapsed,
    this.accrued,
    this.pendingOrders = 0,
    this.onTap,
  });

  final String name;
  final DeviceKind kind;
  final DeviceVisualState state;
  final Duration? elapsed;
  final Money? accrued;
  final int pendingOrders;
  final VoidCallback? onTap;

  static IconData iconFor(DeviceKind k) => switch (k) {
    DeviceKind.ps3 || DeviceKind.ps4 || DeviceKind.ps5 => Icons.sports_esports_rounded,
    DeviceKind.pc => Icons.desktop_windows_rounded,
    DeviceKind.billiard => Icons.sports_baseball_rounded,
    DeviceKind.room => Icons.meeting_room_rounded,
  };

  static String kindLabel(DeviceKind k, GlLocalizations l) => switch (k) {
    DeviceKind.ps3 => l.kindPs3,
    DeviceKind.ps4 => l.kindPs4,
    DeviceKind.ps5 => l.kindPs5,
    DeviceKind.pc => l.kindPc,
    DeviceKind.billiard => l.kindBilliard,
    DeviceKind.room => l.kindRoom,
  };

  @override
  Widget build(BuildContext context) {
    final l = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final active = state == DeviceVisualState.running || state == DeviceVisualState.paused;
    final accent = state.color;
    final muted = state == DeviceVisualState.disabled;

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: active ? accent.withValues(alpha: 0.7) : GlColors.outline, width: active ? 1.5 : 1),
      ),
      child: InkWell(
        onTap: onTap,
        child: Opacity(
          opacity: muted ? 0.55 : 1,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(iconFor(kind), color: accent, size: 22),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: GlColors.text, fontSize: 16, fontWeight: FontWeight.w700),
                      ),
                    ),
                    if (pendingOrders > 0) ...[
                      const SizedBox(width: 6),
                      Semantics(
                        label: l.ordersPendingSemantics(pendingOrders),
                        excludeSemantics: true,
                        child: Container(
                          key: const Key('device-pending-orders'),
                          constraints: const BoxConstraints(minWidth: 20),
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: GlColors.coral, borderRadius: BorderRadius.circular(10)),
                          child: Text(
                            localizeDigits('$pendingOrders', lang),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: GlColors.background, fontSize: 12, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(kindLabel(kind, l), style: const TextStyle(color: GlColors.textMuted, fontSize: 12)),
                const SizedBox(height: 12),
                if (active && elapsed != null)
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      formatElapsed(elapsed!, lang),
                      key: const Key('device-elapsed'),
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: GlColors.text,
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        fontFeatures: [FontFeature.tabularFigures()],
                        letterSpacing: 1,
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 34),
                const SizedBox(height: 8),
                Row(
                  children: [
                    StatusChip(state),
                    const Spacer(),
                    if (active && accrued != null) ...[
                      const SizedBox(width: 6),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerEnd,
                          child: MoneyText(
                            accrued!,
                            style: TextStyle(color: accent, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

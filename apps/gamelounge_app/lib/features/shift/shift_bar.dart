import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'open_shift_sheet.dart';
import 'shift_providers.dart';

/// The floor's drawer status: a prompt when no shift is open, else the expected cash.
class ShiftBar extends ConsumerWidget {
  const ShiftBar({super.key, required this.branchId});
  final String branchId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final shift = ref.watch(currentShiftProvider(branchId));
    if (!shift.hasValue) return const SizedBox.shrink();
    final s = shift.value;
    if (s == null) {
      return Container(
        key: const Key('floor-open-shift'),
        color: GlColors.amber.withValues(alpha: 0.15),
        padding: const EdgeInsetsDirectional.fromSTEB(16, 6, 8, 6),
        child: Row(
          children: [
            const Icon(Icons.lock_clock, color: GlColors.amber, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(t.shiftNone, style: const TextStyle(color: GlColors.amber))),
            TextButton(
              key: const Key('open-shift-button'),
              onPressed: () => showOpenShiftSheet(context, branchId),
              child: Text(t.openShiftAction),
            ),
          ],
        ),
      );
    }
    return Material(
      color: GlColors.surface,
      child: InkWell(
        key: const Key('shift-bar'),
        onTap: () => context.push('/shift'),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              const Icon(Icons.point_of_sale_rounded, color: GlColors.teal, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(t.shiftBarOpen(s.expectedCash.format(lang)))),
              // Forward affordance; the rounded chevrons do not mirror with text direction.
              Icon(
                Directionality.of(context) == TextDirection.rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                color: GlColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

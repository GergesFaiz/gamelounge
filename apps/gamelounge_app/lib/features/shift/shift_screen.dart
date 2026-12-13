import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../floor/floor_controller.dart';
import 'close_shift_sheet.dart';
import 'expense_sheet.dart';
import 'open_shift_sheet.dart';
import 'shift_providers.dart';

class ShiftScreen extends ConsumerWidget {
  const ShiftScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final branchId = ref.watch(authControllerProvider.select((a) => a.value?.branchId));
    if (branchId != null) ref.watch(floorControllerProvider(branchId)); // the close sheet reads open sessions
    final shift = branchId == null ? null : ref.watch(currentShiftProvider(branchId));

    Widget body() {
      if (branchId == null || shift == null) return Center(child: Text(t.floorNoBranch));
      return switch (shift) {
        AsyncValue(hasValue: true, value: final s?) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _Row(t.shiftOpeningCash, MoneyText(s.openingCash)),
                      _Row(t.shiftExpectedCash, MoneyText(s.expectedCash, style: const TextStyle(fontWeight: FontWeight.w700))),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                key: const Key('expense-button'),
                icon: const Icon(Icons.receipt_long_outlined),
                label: Text(t.expenseAction),
                onPressed: () => showExpenseSheet(context, s),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                key: const Key('close-shift-button'),
                style: FilledButton.styleFrom(backgroundColor: GlColors.coral),
                icon: const Icon(Icons.lock_outline),
                label: Text(t.closeShiftAction),
                onPressed: () => showCloseShiftSheet(context, s),
              ),
            ],
          ),
        AsyncValue(hasValue: true) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t.shiftNone),
                const SizedBox(height: 12),
                FilledButton(
                  key: const Key('open-shift-button'),
                  onPressed: () => showOpenShiftSheet(context, branchId),
                  child: Text(t.openShiftAction),
                ),
              ],
            ),
          ),
        AsyncValue(:final Object error) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(currentShiftProvider(branchId)),
              child: Text('${errorText(error, t)} · ${t.retry}'),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      };
    }

    return Scaffold(key: const Key('shift-screen'), appBar: AppBar(title: Text(t.shiftTitle)), body: body());
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);
  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [Expanded(child: Text(label, style: const TextStyle(color: GlColors.textMuted))), value]),
      );
}

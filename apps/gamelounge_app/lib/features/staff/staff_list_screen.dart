import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../dashboard/dashboard_providers.dart';
import 'create_staff_sheet.dart';
import 'staff_providers.dart';

class StaffListScreen extends ConsumerWidget {
  const StaffListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final isOwner = ref.watch(authControllerProvider.select((a) => a.value?.role == Role.owner));
    final staff = ref.watch(staffListProvider);
    return Scaffold(
      key: const Key('staff-list-screen'),
      appBar: AppBar(title: Text(t.staffTitle)),
      floatingActionButton: isOwner
          ? FloatingActionButton.extended(
              key: const Key('add-staff'),
              icon: const Icon(Icons.person_add_alt_1),
              label: Text(t.staffAdd),
              onPressed: () => showCreateStaffSheet(context),
            )
          : null,
      body: switch (staff) {
        AsyncValue(:final List<Staff> value) when value.isEmpty => Center(child: Text(t.staffNone)),
        AsyncValue(:final List<Staff> value) => ListView(
            padding: const EdgeInsets.all(12),
            children: [for (final s in value) _StaffTile(s)],
          ),
        AsyncValue(:final Object error) => Center(
            child: TextButton(onPressed: () => ref.invalidate(staffListProvider), child: Text('${errorText(error, t)} · ${t.retry}'))),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _StaffTile extends ConsumerWidget {
  const _StaffTile(this.staff);
  final Staff staff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = GlLocalizations.of(context);
    final today = shopToday(ref.watch(deviceClockProvider));
    final payroll = ref.watch(payrollProvider((staffId: staff.id, year: today.year, month: today.month))).value;
    return Card(
      child: ListTile(
        key: Key('staff-${staff.id}'),
        leading: CircleAvatar(child: Text(staff.name.characters.first)),
        title: Text(staff.name),
        subtitle: Text(roleLabel(staff.role, t)),
        trailing: payroll == null
            ? null
            : Tooltip(
                message: t.staffRemaining,
                child: Chip(
                  avatar: const Icon(Icons.account_balance_wallet_outlined, size: 16),
                  label: MoneyText(payroll.remaining),
                ),
              ),
        onTap: () => context.push('/staff/${staff.id}'),
      ),
    );
  }
}

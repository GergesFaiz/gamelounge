import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../dashboard/dashboard_providers.dart';
import 'advance_sheet.dart';
import 'staff_providers.dart';

/// One employee's month: payroll, attendance per day, advances.
class StaffDetailScreen extends ConsumerStatefulWidget {
  const StaffDetailScreen({super.key, required this.staffId});
  final String staffId;

  @override
  ConsumerState<StaffDetailScreen> createState() => _StaffDetailScreenState();
}

class _StaffDetailScreenState extends ConsumerState<StaffDetailScreen> {
  late DateTime _month = () {
    final today = shopToday(ref.read(deviceClockProvider));
    return DateTime(today.year, today.month);
  }();
  String? _savingDay;
  String? _error;

  PayrollKey get _key => (staffId: widget.staffId, year: _month.year, month: _month.month);

  Future<void> _toggle(DateTime day, bool absent) async {
    final t = GlLocalizations.of(context);
    final id = formatApiDate(day);
    if (_savingDay != null) return;
    setState(() {
      _savingDay = id;
      _error = null;
    });
    String? error;
    try {
      await ref.read(apiProvider).recordAttendance(
            widget.staffId,
            date: day,
            status: absent ? AttendanceStatus.present : AttendanceStatus.absent,
          );
      ref.invalidate(payrollProvider(_key));
      await ref.read(payrollProvider(_key).future);
    } on SessionExpired {
      ref.read(authControllerProvider.notifier).sessionExpired();
    } on Exception catch (e) {
      error = errorText(e, t);
    }
    if (!mounted) return;
    setState(() {
      _savingDay = null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final staff = ref.watch(staffListProvider).value?.where((s) => s.id == widget.staffId).firstOrNull;
    final payroll = ref.watch(payrollProvider(_key));
    final today = shopToday(ref.watch(deviceClockProvider));
    final isCurrentMonth = _month.year == today.year && _month.month == today.month;

    return Scaffold(
      key: const Key('staff-detail-screen'),
      appBar: AppBar(title: Text(staff?.name ?? t.staffTitle)),
      floatingActionButton: staff == null
          ? null
          : FloatingActionButton.extended(
              key: const Key('advance-button'),
              icon: const Icon(Icons.payments_outlined),
              label: Text(t.advanceAction),
              onPressed: () => showAdvanceSheet(context, staff),
            ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                key: const Key('month-prev'),
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () => setState(() => _month = DateTime(_month.year, _month.month - 1)),
              ),
              Text(localizeDigits('${_month.month}/${_month.year}', lang), style: Theme.of(context).textTheme.titleMedium),
              IconButton(
                key: const Key('month-next'),
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: isCurrentMonth ? null : () => setState(() => _month = DateTime(_month.year, _month.month + 1)),
              ),
            ],
          ),
          switch (payroll) {
            AsyncValue(:final Payroll value) => _PayrollCard(value),
            AsyncValue(:final Object error) => TextButton(
                onPressed: () => ref.invalidate(payrollProvider(_key)), child: Text('${errorText(error, t)} · ${t.retry}')),
            _ => const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          },
          const SizedBox(height: 16),
          Text(t.attendanceTitle, style: const TextStyle(color: GlColors.textMuted)),
          const SizedBox(height: 8),
          if (payroll.value case final p?)
            _AttendanceGrid(
              month: _month,
              today: today,
              absent: {for (final a in p.attendance) if (a.status == AttendanceStatus.absent) formatApiDate(a.date)},
              savingDay: _savingDay,
              onToggle: _toggle,
            ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
    );
  }
}

class _PayrollCard extends StatelessWidget {
  const _PayrollCard(this.p);
  final Payroll p;

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    Widget row(String label, Widget value, {Key? key}) => Padding(
          key: key,
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [Expanded(child: Text(label, style: const TextStyle(color: GlColors.textMuted))), value]),
        );
    return Card(
      key: const Key('payroll-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(t.payrollTitle, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            row(t.payrollSalary, MoneyText(p.monthlySalary)),
            row(t.payrollAbsentDays, Text(localizeDigits('${p.absentDays}', lang))),
            row(t.payrollDeduction, MoneyText(p.absenceDeduction), key: const Key('payroll-deduction')),
            row(t.payrollAdvances, MoneyText(p.advancesTotal)),
            const Divider(),
            row(t.payrollRemaining, MoneyText(p.remaining, style: const TextStyle(color: GlColors.teal, fontSize: 18, fontWeight: FontWeight.w700)),
                key: const Key('payroll-remaining')),
          ],
        ),
      ),
    );
  }
}

class _AttendanceGrid extends StatelessWidget {
  const _AttendanceGrid({required this.month, required this.today, required this.absent, required this.savingDay, required this.onToggle});
  final DateTime month;
  final DateTime today;
  final Set<String> absent;
  final String? savingDay;
  final void Function(DateTime day, bool absent) onToggle;

  @override
  Widget build(BuildContext context) {
    final lang = Localizations.localeOf(context).languageCode;
    final days = DateTime(month.year, month.month + 1, 0).day;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (var d = 1; d <= days; d++)
          Builder(builder: (context) {
            final day = DateTime(month.year, month.month, d);
            final id = formatApiDate(day);
            final isAbsent = absent.contains(id);
            final future = day.isAfter(today);
            return SizedBox.square(
              dimension: 44,
              child: Material(
                key: Key('day-$d'),
                color: isAbsent ? GlColors.coral.withValues(alpha: 0.25) : GlColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: isAbsent ? GlColors.coral : GlColors.outline),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: future || savingDay != null ? null : () => onToggle(day, isAbsent),
                  child: Center(
                    child: savingDay == id
                        ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : Text(
                            localizeDigits('$d', lang),
                            style: TextStyle(color: future ? GlColors.textMuted.withValues(alpha: 0.5) : GlColors.text),
                          ),
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

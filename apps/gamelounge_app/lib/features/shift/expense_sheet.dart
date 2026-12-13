import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../floor/action_error.dart';
import 'amount_field.dart';
import 'sheet_scaffold.dart';
import 'shift_providers.dart';

Future<void> showExpenseSheet(BuildContext context, ShiftDto shift) => showAppSheet(context, (_) => ExpenseSheet(shift: shift));

class ExpenseSheet extends ConsumerStatefulWidget {
  const ExpenseSheet({super.key, required this.shift});
  final ShiftDto shift;

  @override
  ConsumerState<ExpenseSheet> createState() => _ExpenseSheetState();
}

class _ExpenseSheetState extends ConsumerState<ExpenseSheet> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final error = await runAction(context, ref, () async {
      await ref.read(apiProvider).addExpense(widget.shift.id, amount: parseMoney(_amount.text)!, note: _note.text.trim());
      ref.invalidate(currentShiftProvider(widget.shift.branchId));
    });
    if (!mounted) return;
    if (error == null) return Navigator.of(context).pop();
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    return Form(
      key: _form,
      child: SheetBody(
        title: t.expenseAction,
        children: [
          AmountField(
            key: const Key('expense-amount'),
            controller: _amount,
            label: t.expenseAmount,
            enabled: !_busy,
            autofocus: true,
            validator: (m) => m == null
                ? t.payInvalidAmount
                : m <= Money.zero
                    ? t.expenseAmountPositive
                    : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('expense-note'),
            controller: _note,
            enabled: !_busy,
            maxLength: 200,
            decoration: InputDecoration(labelText: t.expenseNote),
            validator: (v) => (v ?? '').trim().isEmpty ? t.expenseNoteRequired : null,
          ),
          if (_error != null) ErrorLine(_error!),
          const SizedBox(height: 8),
          PrimaryButton(key: const Key('expense-submit'), label: t.expenseSubmit, busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}

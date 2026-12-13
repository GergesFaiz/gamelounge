import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../floor/action_error.dart' show ErrorLine;
import '../shift/amount_field.dart';
import '../shift/sheet_scaffold.dart';
import '../shift/shift_providers.dart';
import 'staff_providers.dart';

Future<void> showAdvanceSheet(BuildContext context, Staff staff) => showAppSheet(context, (_) => AdvanceSheet(staff: staff));

class AdvanceSheet extends ConsumerStatefulWidget {
  const AdvanceSheet({super.key, required this.staff});
  final Staff staff;

  @override
  ConsumerState<AdvanceSheet> createState() => _AdvanceSheetState();
}

class _AdvanceSheetState extends ConsumerState<AdvanceSheet> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _note = TextEditingController();
  var _fromDrawer = false;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final t = GlLocalizations.of(context);
    if (_busy || !_form.currentState!.validate()) return;
    final branchId = ref.read(authControllerProvider).value?.branchId;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await ref.read(apiProvider).giveAdvance(
            widget.staff.id,
            amount: parseMoney(_amount.text)!,
            note: _note.text.trim().isEmpty ? null : _note.text.trim(),
            payFromDrawer: _fromDrawer,
            branchId: _fromDrawer ? branchId : null,
          );
      ref.invalidate(payrollProvider);
      if (_fromDrawer && branchId != null) ref.invalidate(currentShiftProvider(branchId));
      if (mounted) Navigator.of(context).pop();
      return;
    } on ApiError catch (e) {
      error = e.status == 409 && _fromDrawer ? t.advanceNoShift : errorText(e, t);
    } on SessionExpired {
      ref.read(authControllerProvider.notifier).sessionExpired();
      return;
    } on ApiUnreachable catch (e) {
      error = errorText(e, t);
    }
    if (!mounted) return;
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
        title: '${t.advanceAction} · ${widget.staff.name}',
        children: [
          AmountField(
            key: const Key('advance-amount'),
            controller: _amount,
            label: t.advanceAmount,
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
            key: const Key('advance-note'),
            controller: _note,
            enabled: !_busy,
            maxLength: 200,
            decoration: InputDecoration(labelText: t.advanceNote),
          ),
          SwitchListTile(
            key: const Key('advance-from-drawer'),
            contentPadding: EdgeInsets.zero,
            title: Text(t.advanceFromDrawer),
            value: _fromDrawer,
            onChanged: _busy ? null : (v) => setState(() => _fromDrawer = v),
          ),
          if (_error != null) ErrorLine(_error!, key: const Key('advance-error')),
          const SizedBox(height: 12),
          PrimaryButton(key: const Key('advance-submit'), label: t.advanceSubmit, busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}

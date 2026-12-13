import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../floor/action_error.dart';
import '../shift/amount_field.dart';
import '../shift/sheet_scaffold.dart';
import 'staff_providers.dart';

Future<void> showCreateStaffSheet(BuildContext context) => showAppSheet(context, (_) => const CreateStaffSheet());

/// Owner only: creates a staff account that can sign in with phone + password.
class CreateStaffSheet extends ConsumerStatefulWidget {
  const CreateStaffSheet({super.key});

  @override
  ConsumerState<CreateStaffSheet> createState() => _CreateStaffSheetState();
}

class _CreateStaffSheetState extends ConsumerState<CreateStaffSheet> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _salary = TextEditingController();
  var _role = Role.cashier;
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_name, _phone, _password, _salary]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final error = await runAction(context, ref, () async {
      await ref.read(apiProvider).createStaff(
            name: _name.text.trim(),
            phone: _phone.text.trim(),
            password: _password.text,
            role: _role,
            monthlySalary: parseMoney(_salary.text)!,
          );
      ref.invalidate(staffListProvider);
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
    String? required(String? v) => (v ?? '').trim().isEmpty ? t.errorRequired : null;
    return Form(
      key: _form,
      child: SheetBody(
        title: t.staffAdd,
        children: [
          TextFormField(key: const Key('staff-name'), controller: _name, decoration: InputDecoration(labelText: t.staffName), validator: required),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('staff-phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: t.loginPhone),
            validator: required,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const Key('staff-password'),
            controller: _password,
            obscureText: true,
            decoration: InputDecoration(labelText: t.loginPassword),
            validator: (v) => (v ?? '').length < 8 ? t.passwordMin : null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<Role>(
            key: const Key('staff-role'),
            initialValue: _role,
            decoration: InputDecoration(labelText: t.staffRole),
            items: [for (final r in [Role.cashier, Role.manager]) DropdownMenuItem(value: r, child: Text(roleLabel(r, t)))],
            onChanged: (r) => setState(() => _role = r ?? Role.cashier),
          ),
          const SizedBox(height: 12),
          AmountField(
            key: const Key('staff-salary'),
            controller: _salary,
            label: t.staffSalary,
            validator: (m) => m == null ? t.payInvalidAmount : null,
          ),
          if (_error != null) ErrorLine(_error!),
          const SizedBox(height: 16),
          PrimaryButton(key: const Key('staff-submit'), label: t.staffCreate, busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}

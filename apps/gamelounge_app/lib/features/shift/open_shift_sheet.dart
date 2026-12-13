import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/providers.dart';
import '../floor/action_error.dart';
import 'amount_field.dart';
import 'sheet_scaffold.dart';
import 'shift_providers.dart';

Future<void> showOpenShiftSheet(BuildContext context, String branchId) =>
    showAppSheet(context, (_) => OpenShiftSheet(branchId: branchId));

class OpenShiftSheet extends ConsumerStatefulWidget {
  const OpenShiftSheet({super.key, required this.branchId});
  final String branchId;

  @override
  ConsumerState<OpenShiftSheet> createState() => _OpenShiftSheetState();
}

class _OpenShiftSheetState extends ConsumerState<OpenShiftSheet> {
  final _form = GlobalKey<FormState>();
  final _cash = TextEditingController();
  var _busy = false;
  String? _error;

  @override
  void dispose() {
    _cash.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    final error = await runAction(context, ref, () async {
      await ref.read(apiProvider).openShift(widget.branchId, parseMoney(_cash.text)!);
      ref.invalidate(currentShiftProvider(widget.branchId));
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
        title: t.openShiftAction,
        children: [
          AmountField(
            key: const Key('opening-cash'),
            controller: _cash,
            label: t.openingCashLabel,
            enabled: !_busy,
            autofocus: true,
            validator: (m) => m == null ? t.payInvalidAmount : null,
          ),
          if (_error != null) ErrorLine(_error!),
          const SizedBox(height: 16),
          PrimaryButton(key: const Key('open-shift-submit'), label: t.openShiftSubmit, busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}

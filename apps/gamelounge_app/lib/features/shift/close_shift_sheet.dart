import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../floor/action_error.dart' show ErrorLine;
import '../floor/floor_controller.dart';
import 'amount_field.dart';
import 'sheet_scaffold.dart';
import 'shift_providers.dart';

Future<void> showCloseShiftSheet(BuildContext context, ShiftDto shift) => showAppSheet(context, (_) => CloseShiftSheet(shift: shift));

class CloseShiftSheet extends ConsumerStatefulWidget {
  const CloseShiftSheet({super.key, required this.shift});
  final ShiftDto shift;

  @override
  ConsumerState<CloseShiftSheet> createState() => _CloseShiftSheetState();
}

class _CloseShiftSheetState extends ConsumerState<CloseShiftSheet> {
  final _form = GlobalKey<FormState>();
  final _counted = TextEditingController();
  var _busy = false;
  String? _error;
  ShiftSummaryDto? _summary;

  @override
  void dispose() {
    _counted.dispose();
    super.dispose();
  }

  bool _anySessionOpen() {
    final floor = ref.read(floorControllerProvider(widget.shift.branchId)).value;
    return floor?.devices.any((d) => d.session != null) ?? false;
  }

  Future<void> _submit() async {
    final t = GlLocalizations.of(context);
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      final summary = await ref.read(apiProvider).closeShift(widget.shift.id, parseMoney(_counted.text)!);
      // The shift is closed now, however the summary is dismissed.
      ref.invalidate(currentShiftProvider(widget.shift.branchId));
      if (!mounted) return;
      setState(() => _summary = summary);
    } on ApiError catch (e) {
      // The known 409: sessions still open. Say it in the user's language.
      error = e.status == 409 && _anySessionOpen() ? t.closeShiftBlocked : errorText(e, t);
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
    final summary = _summary;
    if (summary != null) {
      final diff = summary.difference ?? Money.zero;
      Widget row(String label, Money m, {Key? key, Color? color}) => Padding(
            key: key,
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Expanded(child: Text(label, style: const TextStyle(color: GlColors.textMuted))),
              MoneyText(m, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
            ]),
          );
      return SheetBody(
        key: const Key('shift-summary'),
        title: t.shiftSummaryTitle,
        children: [
          row(t.shiftOpeningCash, summary.openingCash),
          row(t.shiftExpectedCash, summary.expectedCash),
          row(t.shiftCounted, summary.countedCash ?? Money.zero),
          const Divider(),
          row(t.shiftDifference, diff,
              key: const Key('shift-difference'),
              color: diff.isZero
                  ? GlColors.teal
                  : diff.isNegative
                      ? GlColors.coral
                      : GlColors.amber),
          const SizedBox(height: 16),
          PrimaryButton(
            key: const Key('shift-summary-done'),
            label: t.done,
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      );
    }
    return Form(
      key: _form,
      child: SheetBody(
        title: t.closeShiftAction,
        children: [
          AmountField(
            key: const Key('counted-cash'),
            controller: _counted,
            label: t.countedCashLabel,
            enabled: !_busy,
            autofocus: true,
            validator: (m) => m == null ? t.payInvalidAmount : null,
          ),
          if (_error != null) ErrorLine(_error!, key: const Key('close-shift-error')),
          const SizedBox(height: 16),
          PrimaryButton(key: const Key('close-shift-submit'), label: t.closeShiftSubmit, busy: _busy, onPressed: _submit),
        ],
      ),
    );
  }
}

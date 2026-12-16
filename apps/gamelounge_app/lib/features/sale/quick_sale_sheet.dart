import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../checkout/checkout_controller.dart';
import '../checkout/payment_entry.dart';
import '../floor/action_error.dart';
import '../floor/floor_controller.dart';
import '../floor/session_actions_sheet.dart' show activeProductsProvider;
import '../shift/open_shift_sheet.dart';
import 'quick_sale_controller.dart';

Future<void> showQuickSaleSheet(BuildContext context, {required String branchId, required bool canDiscount}) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      // Closing mid-sale would drop the sale id; the sheet closes itself (see PopScope below).
      isDismissible: false,
      enableDrag: false,
      builder: (_) => QuickSaleSheet(branchId: branchId, canDiscount: canDiscount),
    );

enum _Mode { payNow, addToDevice }

/// Sell products without a device (pay now) or put them on a running device's bill.
class QuickSaleSheet extends ConsumerStatefulWidget {
  const QuickSaleSheet({super.key, required this.branchId, required this.canDiscount});
  final String branchId;
  final bool canDiscount;

  @override
  ConsumerState<QuickSaleSheet> createState() => _QuickSaleSheetState();
}

class _QuickSaleSheetState extends ConsumerState<QuickSaleSheet> {
  late final _pay = {for (final m in PaymentMethod.values) m: TextEditingController()};
  final _discount = TextEditingController();
  var _mode = _Mode.payNow;

  @override
  void dispose() {
    for (final c in _pay.values) {
      c.dispose();
    }
    _discount.dispose();
    super.dispose();
  }

  PayCheck _check(Money subtotal) => PayCheck.of(
        subtotal: subtotal,
        discount: widget.canDiscount ? amountOf(_discount.text) : Money.zero,
        amounts: {for (final m in PaymentMethod.values) m: amountOf(_pay[m]!.text)},
      );

  Future<void> _payNow(QuickSaleController ctl) {
    final discount = widget.canDiscount ? amountOf(_discount.text)! : Money.zero;
    return ctl.payNow(PaymentEntry.linesOf(_pay), discount: discount);
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final provider = quickSaleControllerProvider(widget.branchId);
    final state = ref.watch(provider);
    final ctl = ref.read(provider.notifier);
    ref.listen(provider.select((s) => s.done), (_, done) {
      if (!done) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.quickSaleDone)));
      Navigator.of(context).pop();
    });

    final check = _check(state.subtotal);
    final frozen = state.busy || state.retryLocked;
    final canPay = state.lines.isNotEmpty && check.problem == null && !state.busy;
    return PopScope(
      canPop: !frozen,
      child: ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.92),
      child: ListView(
        key: const Key('quick-sale-sheet'),
        padding: EdgeInsetsDirectional.fromSTEB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
        shrinkWrap: true,
        children: [
          Row(children: [
            Expanded(child: Text(t.quickSale, style: Theme.of(context).textTheme.titleLarge)),
            if (!frozen) TextButton(key: const Key('quick-sale-close'), onPressed: () => Navigator.of(context).pop(), child: Text(t.back)),
          ]),
          const SizedBox(height: 8),
          _products(t, frozen, ctl),
          const Divider(height: 24),
          for (final l in state.lines) _lineTile(t, l, frozen, ctl),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(children: [
              Expanded(child: Text(t.checkoutTotal, style: const TextStyle(color: GlColors.textMuted))),
              MoneyText(check.total, key: const Key('quick-sale-total'), style: Theme.of(context).textTheme.titleLarge),
            ]),
          ),
          Wrap(spacing: 8, children: [
            ChoiceChip(
              key: const Key('qs-mode-pay'),
              label: Text(t.quickSalePayNow),
              selected: _mode == _Mode.payNow,
              onSelected: state.retryLocked ? null : (_) => setState(() => _mode = _Mode.payNow),
            ),
            ChoiceChip(
              key: const Key('qs-mode-device'),
              label: Text(t.quickSaleAddToDevice),
              selected: _mode == _Mode.addToDevice,
              onSelected: state.retryLocked ? null : (_) => setState(() => _mode = _Mode.addToDevice),
            ),
          ]),
          if (_mode == _Mode.payNow) ..._payNowBody(t, state, ctl, check, canPay) else ..._deviceBody(t, state, ctl),
          if (state.error != null) ErrorLine(errorText(state.error!, t), key: const Key('quick-sale-error')),
        ],
      ),
    ));
  }

  Widget _products(GlLocalizations t, bool frozen, QuickSaleController ctl) => switch (ref.watch(activeProductsProvider)) {
        AsyncValue(:final List<Product> value) when value.isEmpty => Padding(padding: const EdgeInsets.all(16), child: Text(t.noProducts)),
        AsyncValue(:final List<Product> value) => Column(children: [
            for (final p in value)
              ListTile(
                key: Key('qs-product-${p.id}'),
                dense: true,
                title: Text(p.name),
                trailing: MoneyText(p.price),
                enabled: !frozen,
                onTap: () => ctl.add(p),
              ),
          ]),
        AsyncValue(:final Object error, hasValue: false) => ErrorLine(errorText(error, t)),
        _ => const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
      };

  Widget _lineTile(GlLocalizations t, QuickSaleLine l, bool frozen, QuickSaleController ctl) => ListTile(
        key: Key('qs-line-${l.product.id}'),
        dense: true,
        title: Text('${l.product.name} ×${localizeDigits('${l.quantity}', Localizations.localeOf(context).languageCode)}'),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          MoneyText(l.total),
          IconButton(
            key: Key('qs-remove-${l.product.id}'),
            tooltip: t.removeOneItem,
            icon: const Icon(Icons.remove_circle_outline_rounded),
            onPressed: frozen ? null : () => ctl.remove(l.product),
          ),
        ]),
      );

  List<Widget> _payNowBody(GlLocalizations t, QuickSaleState state, QuickSaleController ctl, PayCheck check, bool canPay) => [
        if (widget.canDiscount)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: TextField(
              key: const Key('discount-field'),
              controller: _discount,
              enabled: !state.busy && !state.retryLocked,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: t.checkoutDiscount,
                suffixText: Localizations.localeOf(context).languageCode == 'ar' ? 'ج.م' : 'EGP',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ),
        PaymentEntry(
          total: check.total,
          check: check,
          controllers: _pay,
          enabled: !state.busy && !state.retryLocked,
          typedElsewhere: _discount.text.trim().isNotEmpty,
          onEdited: (_, _) => setState(() {}),
        ),
        if (state.needsOpenShift)
          Card(
            key: const Key('open-shift-prompt'),
            color: GlColors.amber.withValues(alpha: 0.15),
            child: ListTile(
              leading: const Icon(Icons.lock_clock, color: GlColors.amber),
              title: Text(t.openShiftPrompt),
              trailing: TextButton(
                key: const Key('quick-sale-open-shift'),
                onPressed: () => showOpenShiftSheet(context, widget.branchId),
                child: Text(t.openShiftAction),
              ),
            ),
          ),
        const SizedBox(height: 16),
        PrimaryButton(
          key: const Key('quick-sale-confirm'),
          label: state.retryLocked ? t.retry : t.checkoutConfirm,
          busy: state.busy,
          onPressed: canPay ? () => _payNow(ctl) : null,
        ),
      ];

  List<Widget> _deviceBody(GlLocalizations t, QuickSaleState state, QuickSaleController ctl) {
    final devices = ref.watch(floorControllerProvider(widget.branchId)).value?.devices ?? const <DeviceStateDto>[];
    final open = [
      for (final d in devices)
        if (d.session != null && (d.session!.status == SessionStatus.running || d.session!.status == SessionStatus.paused)) d,
    ];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Text(t.quickSalePickDevice, style: Theme.of(context).textTheme.titleSmall),
      ),
      for (final d in open)
        ListTile(
          key: Key('qs-device-${d.deviceId}'),
          leading: Icon(DeviceCard.iconFor(d.kind)),
          title: Text(d.name),
          enabled: state.lines.isNotEmpty && !state.busy,
          onTap: () => ctl.addToDevice(d.session!.sessionId),
        ),
    ];
  }
}

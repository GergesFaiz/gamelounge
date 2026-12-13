import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gl_api/gl_api.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/error_text.dart';
import '../../app/providers.dart';
import '../floor/floor_controller.dart';
import '../floor/live.dart';
import '../shift/open_shift_sheet.dart';
import 'checkout_controller.dart';

class CheckoutScreen extends ConsumerWidget {
  const CheckoutScreen({super.key, required this.sessionId});
  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authControllerProvider).value;
    final branchId = auth?.branchId;
    return Scaffold(
      key: const Key('checkout-screen'),
      appBar: AppBar(title: Text(GlLocalizations.of(context).checkoutTitle)),
      body: branchId == null
          ? const SizedBox.shrink()
          : _CheckoutForm(args: CheckoutArgs(branchId, sessionId), canDiscount: auth!.role.canManage),
    );
  }
}

class _CheckoutForm extends ConsumerStatefulWidget {
  const _CheckoutForm({required this.args, required this.canDiscount});
  final CheckoutArgs args;
  final bool canDiscount;

  @override
  ConsumerState<_CheckoutForm> createState() => _CheckoutFormState();
}

class _CheckoutFormState extends ConsumerState<_CheckoutForm> {
  late final CheckoutController _ctl = ref.read(checkoutControllerProvider(widget.args).notifier);
  late final Map<PaymentMethod, TextEditingController> _pay = {
    for (final m in PaymentMethod.values) m: TextEditingController(text: _ctl.draft.amounts[m] ?? ''),
  };
  late final _discount = TextEditingController(text: _ctl.draft.discount);

  @override
  void dispose() {
    for (final c in _pay.values) {
      c.dispose();
    }
    _discount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    final provider = checkoutControllerProvider(widget.args);
    final state = ref.watch(provider);
    ref
      ..watch(secondTickerProvider)
      ..watch(floorControllerProvider(widget.args.branchId))
      ..listen(provider.select((s) => s.receipt), (_, receipt) {
        if (receipt == null) return;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t.checkoutDone(receipt.change.format(lang)))));
        context.go('/floor');
      });

    final bill = state.bill;
    if (bill == null) {
      return Center(
        child: state.loadError == null
            ? const CircularProgressIndicator()
            : TextButton(onPressed: _ctl.load, child: Text('${errorText(state.loadError!, t)} · ${t.retry}')),
      );
    }

    final ctl = ref.read(provider.notifier);
    final check = ctl.check(canDiscount: widget.canDiscount);
    final typed = _pay.values.any((c) => c.text.trim().isNotEmpty) || _discount.text.trim().isNotEmpty;
    final problem = typed || check.problem == PayProblem.invalidAmount ? check.message(t) : null;
    final big = Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w700);

    Widget row(String label, Widget value, {Key? key}) => Padding(
          key: key,
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [Expanded(child: Text(label, style: const TextStyle(color: GlColors.textMuted))), value]),
        );

    Widget amountField(Key key, String label, TextEditingController c, void Function(String) save) => Padding(
          padding: const EdgeInsets.only(top: 12),
          child: TextField(
            key: key,
            controller: c,
            enabled: !state.submitting,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: label, suffixText: lang == 'ar' ? 'ج.م' : 'EGP'),
            onChanged: (v) => setState(() => save(v)),
          ),
        );

    String payLabel(PaymentMethod m) => switch (m) {
          PaymentMethod.cash => t.payCash,
          PaymentMethod.instaPay => t.payInstaPay,
          PaymentMethod.wallet => t.payWallet,
        };

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    row(t.checkoutTime, MoneyText(ctl.timeCost() ?? bill.timeCost)),
                    row(t.checkoutItems, MoneyText(bill.itemsTotal)),
                    if (widget.canDiscount) amountField(const Key('discount-field'), t.checkoutDiscount, _discount, (v) => ctl.draft.discount = v),
                    const Divider(height: 24),
                    row(t.checkoutTotal, MoneyText(check.total, style: big), key: const Key('checkout-total')),
                  ],
                ),
              ),
            ),
            for (final m in PaymentMethod.values)
              amountField(Key('pay-${m.name}'), payLabel(m), _pay[m]!, (v) => ctl.draft.amounts[m] = v),
            const SizedBox(height: 12),
            row(t.checkoutPaid, MoneyText(check.paid)),
            row(t.checkoutChange, MoneyText(check.change, style: const TextStyle(color: GlColors.teal, fontWeight: FontWeight.w700)),
                key: const Key('checkout-change')),
            if (problem != null) Text(problem, key: const Key('pay-problem'), style: const TextStyle(color: GlColors.amber)),
            if (state.needsOpenShift)
              Card(
                key: const Key('open-shift-prompt'),
                color: GlColors.amber.withValues(alpha: 0.15),
                child: ListTile(
                  leading: const Icon(Icons.lock_clock, color: GlColors.amber),
                  title: Text(t.openShiftPrompt),
                  trailing: TextButton(
                    key: const Key('checkout-open-shift'),
                    onPressed: () => showOpenShiftSheet(context, widget.args.branchId),
                    child: Text(t.openShiftAction),
                  ),
                ),
              ),
            if (state.error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(state.error!, key: const Key('checkout-error'), style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ),
            const SizedBox(height: 20),
            PrimaryButton(
              key: const Key('checkout-confirm'),
              label: t.checkoutConfirm,
              busy: state.submitting,
              onPressed: check.problem == null ? () => ctl.submit(canDiscount: widget.canDiscount, t: t) : null,
            ),
          ],
        ),
      ),
    );
  }
}

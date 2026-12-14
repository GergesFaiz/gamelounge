import 'package:gl_api/gl_api.dart';
import 'package:gl_core/gl_core.dart';
import 'package:gl_ui/gl_ui.dart';
import 'package:material_ui/material_ui.dart';

import 'checkout_controller.dart';

/// The payment fields (one per method), what was paid, the change, and the live problem message.
/// Shared by checkout and the quick sale. [total] is what is due after any discount; [check], when given,
/// replaces the check computed from [total] (checkout also folds its discount into it). [onProblem] gets
/// the message shown, or null, whenever it changes.
class PaymentEntry extends StatefulWidget {
  const PaymentEntry({
    super.key,
    required this.total,
    required this.controllers,
    required this.onProblem,
    this.check,
    this.enabled = true,
    this.typedElsewhere = false,
    this.onEdited,
  });

  final Money total;
  final Map<PaymentMethod, TextEditingController> controllers;
  final ValueChanged<String?> onProblem;
  final PayCheck? check;
  final bool enabled;

  /// True when the cashier typed something outside these fields (a discount), so a problem shows at once.
  final bool typedElsewhere;
  final void Function(PaymentMethod method, String text)? onEdited;

  /// What the fields hold, as the server's payment lines (zero amounts left out).
  static List<PaymentLine> linesOf(Map<PaymentMethod, TextEditingController> controllers) => [
        for (final m in PaymentMethod.values)
          if ((amountOf(controllers[m]!.text) ?? Money.zero) > Money.zero) PaymentLine(m, amountOf(controllers[m]!.text)!),
      ];

  @override
  State<PaymentEntry> createState() => _PaymentEntryState();
}

class _PaymentEntryState extends State<PaymentEntry> {
  String? _reported;

  @override
  Widget build(BuildContext context) {
    final t = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    return ListenableBuilder(
      listenable: Listenable.merge(widget.controllers.values.toList()),
      builder: (context, _) {
        final check = widget.check ??
            PayCheck.of(
              subtotal: widget.total,
              discount: Money.zero,
              amounts: {for (final m in PaymentMethod.values) m: amountOf(widget.controllers[m]!.text)},
            );
        final typed = widget.typedElsewhere || widget.controllers.values.any((c) => c.text.trim().isNotEmpty);
        final problem = typed || check.problem == PayProblem.invalidAmount ? check.message(t) : null;
        if (problem != _reported) {
          _reported = problem;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) widget.onProblem(problem);
          });
        }

        Widget row(String label, Widget value, {Key? key}) => Padding(
              key: key,
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [Expanded(child: Text(label, style: const TextStyle(color: GlColors.textMuted))), value]),
            );

        String payLabel(PaymentMethod m) => switch (m) {
              PaymentMethod.cash => t.payCash,
              PaymentMethod.instaPay => t.payInstaPay,
              PaymentMethod.wallet => t.payWallet,
            };

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final m in PaymentMethod.values)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: TextField(
                  key: Key('pay-${m.name}'),
                  controller: widget.controllers[m],
                  enabled: widget.enabled,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(labelText: payLabel(m), suffixText: lang == 'ar' ? 'ج.م' : 'EGP'),
                  onChanged: (v) => widget.onEdited?.call(m, v),
                ),
              ),
            const SizedBox(height: 12),
            row(t.checkoutPaid, MoneyText(check.paid)),
            row(t.checkoutChange, MoneyText(check.change, style: const TextStyle(color: GlColors.teal, fontWeight: FontWeight.w700)),
                key: const Key('checkout-change')),
            if (problem != null) Text(problem, key: const Key('pay-problem'), style: const TextStyle(color: GlColors.amber)),
          ],
        );
      },
    );
  }
}

import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

/// A money input that accepts Arabic-Indic digits and `٫` / `,` decimals.
class AmountField extends StatelessWidget {
  const AmountField({super.key, required this.controller, required this.label, this.validator, this.enabled = true, this.autofocus = false});

  final TextEditingController controller;
  final String label;
  final String? Function(Money? amount)? validator;
  final bool enabled;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final ar = Localizations.localeOf(context).languageCode == 'ar';
    return TextFormField(
      controller: controller,
      enabled: enabled,
      autofocus: autofocus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(labelText: label, suffixText: ar ? 'ج.م' : 'EGP'),
      validator: validator == null ? null : (v) => validator!(parseMoney(v ?? '')),
    );
  }
}

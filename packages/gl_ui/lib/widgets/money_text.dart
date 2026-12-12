import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

/// Shows an amount in the current locale (`٣٥٫٥٠ ج.م` / `35.50 EGP`).
class MoneyText extends StatelessWidget {
  const MoneyText(this.money, {super.key, this.style});

  final Money money;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) =>
      Text(money.format(Localizations.localeOf(context).languageCode), style: style);
}

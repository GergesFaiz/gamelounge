import 'package:gl_core/gl_core.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/gen/gl_localizations.dart';

/// Amount entry: a text field (hardware keyboard, any digit script) plus an on-screen keypad.
/// Emits the parsed amount on every change, or `null` while the text is not a valid amount.
class AmountPad extends StatefulWidget {
  const AmountPad({super.key, required this.onChanged, this.initial});

  final ValueChanged<Money?> onChanged;
  final String? initial;

  @override
  State<AmountPad> createState() => _AmountPadState();
}

class _AmountPadState extends State<AmountPad> {
  late final _controller = TextEditingController(text: widget.initial ?? '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _emit() => widget.onChanged(parseMoney(_controller.text));

  void _press(String key) {
    final t = _controller.text;
    _controller.text = key == 'backspace' ? (t.isEmpty ? t : t.substring(0, t.length - 1)) : t + key;
    _controller.selection = TextSelection.collapsed(offset: _controller.text.length);
    _emit();
  }

  @override
  Widget build(BuildContext context) {
    final l = GlLocalizations.of(context);
    final lang = Localizations.localeOf(context).languageCode;
    const keys = ['1', '2', '3', '4', '5', '6', '7', '8', '9', '.', '0', 'backspace'];
    return SizedBox(
      width: 300,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _controller,
            onChanged: (_) => _emit(),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
            decoration: InputDecoration(hintText: l.amountHint),
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 1.8,
            children: [
              for (final k in keys)
                OutlinedButton(
                  key: Key('amount-key-$k'),
                  onPressed: () => _press(k),
                  child: k == 'backspace'
                      ? Icon(Icons.backspace_outlined, semanticLabel: l.amountPadDelete)
                      : Text(k == '.' ? (lang == 'ar' ? '٫' : '.') : localizeDigits(k, lang),
                          style: const TextStyle(fontSize: 20)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

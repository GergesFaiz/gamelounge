// Writes the customer order page's texts from the ARB files.
// Run in packages/gl_ui: dart run tool/export_order_page_strings.dart
import 'dart:convert';
import 'dart:io';

const orderPageStringsPath = '../../src/GameLounge.Api/wwwroot/order/strings.json';

/// `{ar: {key: text}, en: {...}}` for every ARB key starting with `orderPage`.
Map<String, Map<String, String>> buildOrderPageStrings(String arbDir) {
  Map<String, String> read(String lang) {
    final arb = jsonDecode(File('$arbDir/app_$lang.arb').readAsStringSync()) as Map<String, dynamic>;
    return {
      for (final e in arb.entries)
        if (e.key.startsWith('orderPage')) e.key: e.value as String,
    };
  }

  return {'ar': read('ar'), 'en': read('en')};
}

void main() {
  const encoder = JsonEncoder.withIndent('  ');
  File(orderPageStringsPath).writeAsStringSync('${encoder.convert(buildOrderPageStrings('lib/l10n'))}\n');
}

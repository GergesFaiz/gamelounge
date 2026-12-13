import 'money.dart';

const _arabicIndicZero = 0x0660;
const _persianZero = 0x06F0;

/// Replaces Arabic-Indic (٠–٩) and Persian (۰–۹) digits with ASCII digits; other characters are kept.
String normalizeDigits(String s) {
  final out = StringBuffer();
  for (final rune in s.runes) {
    if (rune >= _arabicIndicZero && rune <= _arabicIndicZero + 9) {
      out.writeCharCode(0x30 + rune - _arabicIndicZero);
    } else if (rune >= _persianZero && rune <= _persianZero + 9) {
      out.writeCharCode(0x30 + rune - _persianZero);
    } else {
      out.writeCharCode(rune);
    }
  }
  return out.toString();
}

/// Writes ASCII digits in the locale's script: Arabic-Indic for `ar`, unchanged otherwise.
String localizeDigits(String s, String languageCode) => languageCode != 'ar'
    ? s
    : String.fromCharCodes(s.codeUnits.map((c) => c >= 0x30 && c <= 0x39 ? _arabicIndicZero + c - 0x30 : c));

// At most nine digits of pounds: far above any café bill, and the piaster value stays exact in an int
// (a longer run of digits from a stuck key or a paste is rejected, never wrapped or thrown).
final _amount = RegExp(r'^(\d{1,9})(?:[.,٫](\d{1,2}))?$');

/// Parses a non-negative EGP amount typed by a person: any digit script, and `.`, `,` or `٫` as the
/// decimal separator, at most two decimals and nine digits of pounds. Anything else is `null` — never a silent zero.
Money? parseMoney(String s) {
  final m = _amount.firstMatch(normalizeDigits(s.trim()));
  if (m == null) return null;
  final pounds = int.parse(m.group(1)!);
  final fraction = (m.group(2) ?? '').padRight(2, '0');
  return Money(pounds * 100 + int.parse(fraction));
}

import 'package:gl_core/gl_core.dart';
import 'package:test/test.dart';

void main() {
  test('arabic_indic_digits_normalize', () => expect(normalizeDigits('٠١٠١٢٣٤٥٦٧٨'), '01012345678'));
  test('persian_digits_normalize', () => expect(normalizeDigits('۱۲۳'), '123'));
  test('localize_digits_ar', () => expect(localizeDigits('01:02:03', 'ar'), '٠١:٠٢:٠٣'));
  test('localize_digits_en_unchanged', () => expect(localizeDigits('01:02', 'en'), '01:02'));
  test('other_text_is_kept', () => expect(normalizeDigits('PS5-٣'), 'PS5-3'));

  group('parseMoney', () {
    test('arabic digits with arabic decimal separator', () => expect(parseMoney('٣٥٫٥'), const Money(3550)));
    test('comma decimal', () => expect(parseMoney('35,5'), const Money(3550)));
    test('dot decimal', () => expect(parseMoney('35.5'), const Money(3550)));
    test('integer', () => expect(parseMoney('120'), const Money(12000)));
    test('two decimals', () => expect(parseMoney(' 0.05 '), const Money(5)));
    test('persian digits', () => expect(parseMoney('۱۰'), const Money(1000)));
    test('nine digit pounds is the largest accepted amount', () => expect(parseMoney('999999999'), const Money(99999999900)));
    for (final long in ['9999999999', '99999999999999999', '99999999999999999999']) {
      test('rejects overlong "$long" instead of wrapping or throwing', () => expect(parseMoney(long), isNull));
    }
    for (final bad in ['', '   ', 'abc', '1.2.3', '1.234', '-5', '٣٥ ج', '.', '5.']) {
      test('rejects "$bad"', () => expect(parseMoney(bad), isNull));
    }
  });
}
